import { betterAuth } from 'better-auth';
import { drizzleAdapter } from 'better-auth/adapters/drizzle';
import { emailOTP } from 'better-auth/plugins/email-otp';
import { magicLink } from 'better-auth/plugins/magic-link';
import { getDb } from '../db/client';
import { account, session, user, verification } from '../db/schema';
import { magicLinkMail, otpMail, sendMail } from '../lib/email';

export interface AuthEnv {
  DB: D1Database;
  PUBLIC_SITE_URL: string;
  BETTER_AUTH_SECRET?: string;
  GOOGLE_CLIENT_ID?: string;
  GOOGLE_CLIENT_SECRET?: string;
  /** Compte de démonstration pour la revue des stores (secrets Worker) : cette adresse reçoit toujours ce code, sans e-mail. */
  DEMO_EMAIL?: string;
  DEMO_CODE?: string;
}

export const MAGIC_LINK_TTL_S = 15 * 60;
export const OTP_TTL_S = 10 * 60;

/** Origine publique : celle de la requête en local / préprod, sinon PUBLIC_SITE_URL (jamais un Host arbitraire). */
export function authBaseURL(env: AuthEnv, requestUrl: string): string {
  const u = new URL(requestUrl);
  const local = ['localhost', '127.0.0.1', '[::1]'].includes(u.hostname) || u.hostname.endsWith('.workers.dev');
  return local ? u.origin : env.PUBLIC_SITE_URL;
}

export const googleEnabled = (env: AuthEnv) => Boolean(env.GOOGLE_CLIENT_ID && env.GOOGLE_CLIENT_SECRET);

function build(env: AuthEnv, baseURL: string) {
  if (!env.BETTER_AUTH_SECRET) throw new Error('BETTER_AUTH_SECRET manquant');
  const google = googleEnabled(env)
    ? { google: { clientId: env.GOOGLE_CLIENT_ID!, clientSecret: env.GOOGLE_CLIENT_SECRET!, prompt: 'select_account' as const } }
    : {};
  const isDemo = (email: string) => Boolean(env.DEMO_EMAIL && /^\d{6}$/.test(env.DEMO_CODE ?? '') && email.toLowerCase() === env.DEMO_EMAIL.toLowerCase());
  return betterAuth({
    baseURL,
    basePath: '/api/auth',
    // emailOTP expose aussi mot de passe oublié et vérification d'adresse : seule la connexion par code sert ici.
    disabledPaths: ['/email-otp/request-password-reset', '/forget-password/email-otp', '/email-otp/reset-password', '/email-otp/verify-email', '/email-otp/check-verification-otp'],
    secret: env.BETTER_AUTH_SECRET,
    trustedOrigins: [baseURL],
    onAPIError: { errorURL: '/fr/connexion/?erreur=google' },
    database: drizzleAdapter(getDb(env), { provider: 'sqlite', schema: { user, session, account, verification } }),
    user: {
      additionalFields: {
        // input:false : ni le rôle ni le profil ne se fixent via l'API d'inscription.
        role: { type: 'string', input: false, defaultValue: 'user' },
        publicName: { type: 'string', required: false, input: false },
        lang: { type: 'string', input: false, defaultValue: 'fr' },
      },
    },
    socialProviders: google,
    // 30 jours sans visite avant de redemander une connexion ; chaque jour d'usage repousse l'échéance (src/middleware.ts relaie le cookie).
    session: { expiresIn: 30 * 24 * 60 * 60 },
    plugins: [
      magicLink({
        expiresIn: MAGIC_LINK_TTL_S,
        storeToken: 'hashed', // une fuite de la base ne donne pas de lien valide
        sendMagicLink: async ({ email, url }) => sendMail({ to: email, ...magicLinkMail(url, MAGIC_LINK_TTL_S / 60) }),
      }),
      // Connexion dans l'app (webview : ni Google ni lien magique). Compte créé à la première connexion, comme le lien magique.
      emailOTP({
        expiresIn: OTP_TTL_S,
        allowedAttempts: 3,
        // Chiffré avec BETTER_AUTH_SECRET : un simple hachage de 6 chiffres se retrouve par force brute depuis une copie de la base.
        storeOTP: 'encrypted',
        // Le plugin expose aussi vérification d'adresse et mot de passe oublié : seul le code de connexion part.
        sendVerificationOTP: async ({ email, otp, type }) => {
          if (type === 'sign-in' && !isDemo(email)) await sendMail({ to: email, ...otpMail(otp, OTP_TTL_S / 60) });
        },
        // Les relecteurs Apple / Google ne lisent pas notre boîte mail : code fixe pour la seule adresse de démonstration.
        // shortcut: ce code ne change pas d'une demande à l'autre, seul le limiteur par IP freine une recherche exhaustive ; adresse dédiée sans rôle, secrets posés seulement pendant une revue.
        generateOTP: ({ email, type }) => (type === 'sign-in' && isDemo(email) ? env.DEMO_CODE : undefined),
      }),
    ],
    // shortcut: compteur en mémoire par isolat Worker (pas de table rate_limit, schéma figé) ; passer à `storage: 'database'` via migration si abus constaté.
    rateLimit: { enabled: true, window: 60, max: 5, customRules: { '/get-session': false } },
    advanced: {
      useSecureCookies: true,
      ipAddress: { ipAddressHeaders: ['cf-connecting-ip'] },
    },
  });
}

export type Auth = ReturnType<typeof build>;
export type SessionUser = Auth['$Infer']['Session']['user'];

// Une instance par origine et par isolat : le limiteur en mémoire doit survivre entre requêtes.
const cache = new Map<string, { db: D1Database; auth: Auth }>();

export function getAuth(env: AuthEnv, requestUrl: string): Auth {
  const baseURL = authBaseURL(env, requestUrl);
  const hit = cache.get(baseURL);
  if (hit && hit.db === env.DB) return hit.auth;
  const auth = build(env, baseURL);
  cache.set(baseURL, { db: env.DB, auth });
  return auth;
}

/**
 * Appelle un endpoint Better Auth via son handler HTTP (limiteur, contrôle d'origine)
 * depuis un formulaire serveur. Renvoie la réponse brute (Set-Cookie compris).
 */
export function callAuth(env: AuthEnv, request: Request, path: string, body?: unknown): Promise<Response> {
  const base = authBaseURL(env, request.url);
  const headers = new Headers({ origin: base, 'content-type': 'application/json' });
  for (const h of ['cookie', 'cf-connecting-ip', 'user-agent']) {
    const v = request.headers.get(h);
    if (v) headers.set(h, v);
  }
  return getAuth(env, request.url).handler(
    new Request(`${base}/api/auth${path}`, { method: 'POST', headers, body: JSON.stringify(body ?? {}) }),
  );
}

/**
 * Chemin interne sûr pour `?next=` (pas d'URL absolue ni de `//hôte`), rendu normalisé : `/.//hôte` est un chemin interne à la lecture,
 * mais devient `//hôte` dès qu'une route le résout pour bâtir son `Location`.
 */
export function safeNext(next: string | null | undefined, fallback = '/fr/passport/'): string {
  if (!next || !next.startsWith('/') || next.includes('\\') || /[\x00-\x1f]/.test(next)) return fallback;
  const u = new URL(next, 'https://x.invalid');
  const out = u.pathname + u.search + u.hash;
  return u.origin !== 'https://x.invalid' || out.startsWith('//') ? fallback : out;
}
