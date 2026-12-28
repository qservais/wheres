import { betterAuth } from 'better-auth';
import { APIError, createAuthMiddleware } from 'better-auth/api';
import { lte, sql } from 'drizzle-orm';
import { drizzleAdapter } from 'better-auth/adapters/drizzle';
import { emailOTP } from 'better-auth/plugins/email-otp';
import { magicLink } from 'better-auth/plugins/magic-link';
import { getDb, type Db } from '../db/client';
import { account, mailSends, rateLimit, session, user, verification } from '../db/schema';
import { GOOGLE_IOS_CLIENT_ID, IOS_BUNDLE_ID } from '../lib/app';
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

/** Par IP, par chemin et par minute : une tablée de dix sur le Wi-Fi d'un café (une seule IP publique) crée ses passeports dans la même minute, avec de la marge pour une faute de frappe. */
const PER_IP = { window: 60, max: 15 };
/** Liens et codes de connexion par adresse et par heure. */
export const MAIL_MAX = 5;
const MAIL_WINDOW_MS = 60 * 60 * 1000;
/** Les deux endpoints d'envoi. */
const MAIL_PATHS = ['/sign-in/magic-link', '/email-otp/send-verification-otp'];
/** `code` d'un refus par adresse : le 429 par IP, lui, n'en porte pas. */
export const MAIL_LIMIT_CODE = 'TOO_MANY_MAILS';
/** Le refus, avec l'attente (secondes) : la même phrase sur le site et dans l'app. */
export const mailLimitText = (wait: number) => { const m = Math.ceil(wait / 60); return `Trop de demandes pour cette adresse. Réessaie dans ${m}\u00A0minute${m > 1 ? 's' : ''}.`; };

/**
 * Compte une demande de lien ou de code pour cette adresse ; au-delà de MAIL_MAX par heure, les secondes à attendre, sinon 0. On compte les
 * demandes sans jamais regarder s'il existe un compte : le refus ne le révèle pas. Le limiteur par IP ne borne pas ce qu'une
 * adresse reçoit depuis mille IP, ni le nombre de codes (3 essais chacun) qu'on peut tirer pour un même compte.
 * shortcut: seul le « +suffixe » est replié ; les points de Gmail font des adresses distinctes. À normaliser par fournisseur si l'abus se voit.
 */
async function mailWait(db: Db, email: string): Promise<number> {
  const address = email.trim().toLowerCase().replace(/\+[^@]*(?=@)/, '');
  const key = [...new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(address)))].map((b) => b.toString(16).padStart(2, '0')).join('');
  const now = Date.now();
  const [, [row]] = await db.batch([
    db.delete(mailSends).where(lte(mailSends.since, new Date(now - MAIL_WINDOW_MS))),
    db.insert(mailSends).values({ key, count: 1, since: new Date(now) })
      .onConflictDoUpdate({ target: mailSends.key, set: { count: sql`${mailSends.count} + 1` } }).returning({ count: mailSends.count, since: mailSends.since }),
  ]);
  return row.count <= MAIL_MAX ? 0 : Math.max(1, Math.ceil((+row.since + MAIL_WINDOW_MS - now) / 1000));
}

export const googleEnabled = (env: AuthEnv) => Boolean(env.GOOGLE_CLIENT_ID && env.GOOGLE_CLIENT_SECRET);

function build(env: AuthEnv, baseURL: string) {
  if (!env.BETTER_AUTH_SECRET) throw new Error('BETTER_AUTH_SECRET manquant');
  const google = googleEnabled(env)
    ? { google: { clientId: [env.GOOGLE_CLIENT_ID!, GOOGLE_IOS_CLIENT_ID], clientSecret: env.GOOGLE_CLIENT_SECRET!, prompt: 'select_account' as const } }
    : {};
  const db = getDb(env);
  const isDemo = (email: string) => Boolean(env.DEMO_EMAIL && /^\d{6}$/.test(env.DEMO_CODE ?? '') && email.toLowerCase() === env.DEMO_EMAIL.toLowerCase());
  return betterAuth({
    baseURL,
    basePath: '/api/auth',
    // emailOTP expose aussi mot de passe oublié et vérification d'adresse : seule la connexion par code sert ici.
    disabledPaths: ['/email-otp/request-password-reset', '/forget-password/email-otp', '/email-otp/reset-password', '/email-otp/verify-email', '/email-otp/check-verification-otp'],
    secret: env.BETTER_AUTH_SECRET,
    trustedOrigins: [baseURL],
    onAPIError: { errorURL: '/fr/connexion/?erreur=google' },
    database: drizzleAdapter(db, { provider: 'sqlite', schema: { user, session, account, verification, rateLimit } }),
    hooks: {
      // Avant qu'un jeton ou un code soit créé : au-delà du plafond, rien n'est créé ni envoyé, et la réponse le dit (429, Retry-After).
      before: createAuthMiddleware(async (ctx) => {
        const email = (ctx.body as { email?: unknown } | undefined)?.email;
        if (!MAIL_PATHS.includes(ctx.path) || typeof email !== 'string') return;
        const wait = await mailWait(db, email);
        if (wait) throw new APIError('TOO_MANY_REQUESTS', { code: MAIL_LIMIT_CODE, message: mailLimitText(wait) }, { 'retry-after': String(wait) });
      }),
    },
    user: {
      additionalFields: {
        // input:false : ni le rôle ni le profil ne se fixent via l'API d'inscription.
        role: { type: 'string', input: false, defaultValue: 'user' },
        publicName: { type: 'string', required: false, input: false },
        lang: { type: 'string', input: false, defaultValue: 'fr' },
      },
    },
    // Apple : jeton d'identité de l'app iPhone seulement (audience = identifiant de l'app). Pas de parcours web, donc pas de secret.
    socialProviders: { ...google, apple: { clientId: IOS_BUNDLE_ID } },
    // 30 jours sans visite avant de redemander une connexion ; chaque jour d'usage repousse l'échéance (src/middleware.ts relaie le cookie).
    session: { expiresIn: 30 * 24 * 60 * 60 },
    plugins: [
      magicLink({
        expiresIn: MAGIC_LINK_TTL_S,
        rateLimit: PER_IP,
        storeToken: 'hashed', // une fuite de la base ne donne pas de lien valide
        sendMagicLink: async ({ email, url }) => sendMail({ to: email, ...magicLinkMail(url, MAGIC_LINK_TTL_S / 60) }),
      }),
      // Connexion par code dans l'app (le lien magique s'ouvrirait dans le navigateur) et repli sur le web quand le lien ne marche pas. Compte créé à la première connexion, comme le lien magique.
      emailOTP({
        expiresIn: OTP_TTL_S,
        allowedAttempts: 3,
        rateLimit: PER_IP,
        // Chiffré avec BETTER_AUTH_SECRET : un simple hachage de 6 chiffres se retrouve par force brute depuis une copie de la base.
        storeOTP: 'encrypted',
        // Le plugin expose aussi vérification d'adresse et mot de passe oublié : seul le code de connexion part.
        sendVerificationOTP: async ({ email, otp, type }) => {
          if (type === 'sign-in' && !isDemo(email)) await sendMail({ to: email, ...otpMail(otp, OTP_TTL_S / 60) });
        },
        // Les relecteurs Apple / Google ne lisent pas notre boîte mail : code fixe pour la seule adresse de démonstration.
        // shortcut: ce code ne change pas d'une demande à l'autre ; le plafond par adresse (3 essais par demande, MAIL_MAX demandes par heure) freine une recherche exhaustive. Adresse dédiée sans rôle, secrets posés seulement pendant une revue.
        generateOTP: ({ email, type }) => (type === 'sign-in' && isDemo(email) ? env.DEMO_CODE : undefined),
      }),
    ],
    // Compteurs en base (table rate_limit) : en mémoire, chaque isolat Worker avait le sien et repartait de zéro.
    // La règle par défaut de /sign-in/social (3 par 10 s) bloquerait la tablée qui choisit Google.
    rateLimit: { enabled: true, storage: 'database', ...PER_IP, customRules: { '/get-session': false, '/sign-in/social': PER_IP } },
    advanced: {
      useSecureCookies: true,
      ipAddress: { ipAddressHeaders: ['cf-connecting-ip'] },
    },
  });
}

export type Auth = ReturnType<typeof build>;
export type SessionUser = Auth['$Infer']['Session']['user'];

// Une instance par origine et par isolat : inutile de reconstruire Better Auth à chaque requête.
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
