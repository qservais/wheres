import { betterAuth } from 'better-auth';
import { drizzleAdapter } from 'better-auth/adapters/drizzle';
import { magicLink } from 'better-auth/plugins/magic-link';
import { getDb } from '../db/client';
import { account, session, user, verification } from '../db/schema';
import { magicLinkMail, sendMail } from '../lib/email';

export interface AuthEnv {
  DB: D1Database;
  PUBLIC_SITE_URL: string;
  BETTER_AUTH_SECRET?: string;
  GOOGLE_CLIENT_ID?: string;
  GOOGLE_CLIENT_SECRET?: string;
}

export const MAGIC_LINK_TTL_S = 15 * 60;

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
  return betterAuth({
    baseURL,
    basePath: '/api/auth',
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
    plugins: [
      magicLink({
        expiresIn: MAGIC_LINK_TTL_S,
        storeToken: 'hashed', // une fuite de la base ne donne pas de lien valide
        sendMagicLink: async ({ email, url }) => sendMail({ to: email, ...magicLinkMail(url, MAGIC_LINK_TTL_S / 60) }),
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

/** Chemin interne sûr pour `?next=` (pas d'URL absolue ni de `//hôte`). */
export function safeNext(next: string | null | undefined, fallback = '/fr/passport/'): string {
  if (!next || !next.startsWith('/') || next.startsWith('//') || next.includes('\\')) return fallback;
  return next;
}
