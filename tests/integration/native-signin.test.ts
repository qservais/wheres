import { env as testEnv } from 'cloudflare:workers';
import { applyD1Migrations } from 'cloudflare:test';
import { exportJWK, generateKeyPair, SignJWT } from 'jose';
import { afterAll, beforeAll, describe, expect, it, vi } from 'vitest';
import { callAuth } from '../../src/auth/auth';
import { getDb } from '../../src/db/client';
import { GOOGLE_IOS_CLIENT_ID, IOS_BUNDLE_ID } from '../../src/lib/app';

// Connexion Apple et Google de l'app iPhone : la coque rend un jeton d'identité signé, le serveur le vérifie (clés publiques simulées ici).
const env = { ...testEnv, GOOGLE_CLIENT_ID: 'web.apps.googleusercontent.com', GOOGLE_CLIENT_SECRET: 'x' };
const ISSUERS = { apple: 'https://appleid.apple.com', google: 'https://accounts.google.com' };
type Provider = keyof typeof ISSUERS;
let privateKey: CryptoKey;

beforeAll(async () => {
  await applyD1Migrations(testEnv.DB, testEnv.TEST_MIGRATIONS);
  const pair = await generateKeyPair('RS256', { extractable: true });
  privateKey = pair.privateKey;
  const keys = [{ ...(await exportJWK(pair.publicKey)), kid: 'k1', alg: 'RS256', use: 'sig' }];
  vi.stubGlobal('fetch', async () => Response.json({ keys }));
});
afterAll(() => vi.unstubAllGlobals());

const sha256 = async (s: string) => [...new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(s)))].map((b) => b.toString(16).padStart(2, '0')).join('');
const token = (provider: Provider, claims: Record<string, unknown>, audience: string) =>
  new SignJWT({ email_verified: true, ...claims }).setProtectedHeader({ alg: 'RS256', kid: 'k1' }).setIssuer(ISSUERS[provider]).setAudience(audience).setIssuedAt().setExpirationTime('10m').sign(privateKey);
let n = 0;
const signIn = (provider: Provider, idToken: object) =>
  callAuth(env, new Request('http://localhost:4321/fr/connexion/', { headers: { 'cf-connecting-ip': `10.4.0.${++n}` } }), '/sign-in/social', { provider, idToken });
const hasSession = (res: Response) => res.headers.getSetCookie().some((c) => /session_token=[^;]+/.test(c) && !/Max-Age=0/i.test(c));
const users = (email: string) => getDb(env).query.user.findMany({ where: (t, { eq }) => eq(t.email, email) });

describe('connexion native de l’app iPhone', () => {
  it('Google : le jeton de l’app ouvre une session et crée le compte', async () => {
    const res = await signIn('google', { token: await token('google', { sub: 'g1', email: 'g@example.com', name: 'Ada', nonce: 'n1' }, GOOGLE_IOS_CLIENT_ID), nonce: 'n1' });
    expect(res.status).toBe(200);
    expect(hasSession(res)).toBe(true);
    expect((await users('g@example.com')).map((u) => [u.name, u.emailVerified, u.role])).toEqual([['Ada', true, 'user']]);
  });

  it('même adresse vérifiée : Apple rejoint le compte existant, pas de second passeport', async () => {
    const [before] = await users('g@example.com');
    const res = await signIn('apple', { token: await token('apple', { sub: 'a1', email: 'g@example.com', nonce: await sha256('n2') }, IOS_BUNDLE_ID), nonce: 'n2' });
    expect(res.status).toBe(200);
    expect((await users('g@example.com')).map((u) => u.id)).toEqual([before.id]);
  });

  it('Apple : adresse masquée et nom donné à la première connexion', async () => {
    const res = await signIn('apple', {
      token: await token('apple', { sub: 'a2', email: 'x1@privaterelay.appleid.com', nonce: await sha256('n3') }, IOS_BUNDLE_ID), nonce: 'n3',
      user: { name: { firstName: 'Grace', lastName: 'H' } },
    });
    expect(res.status).toBe(200);
    expect((await users('x1@privaterelay.appleid.com')).map((u) => u.name)).toEqual(['Grace H']);
  });

  it('refusés sans session : jeton d’une autre app, autre nonce, adresse non vérifiée d’un compte existant, jeton vide', async () => {
    const bad = [
      await signIn('google', { token: await token('google', { sub: 'g9', email: 'evil@example.com', nonce: 'n' }, 'autre.apps.googleusercontent.com'), nonce: 'n' }),
      await signIn('apple', { token: await token('apple', { sub: 'a9', email: 'evil@example.com', nonce: 'n' }, 'com.autre.app'), nonce: 'n' }),
      await signIn('google', { token: await token('google', { sub: 'g9', email: 'evil@example.com', nonce: 'rejoué' }, GOOGLE_IOS_CLIENT_ID), nonce: 'n' }),
      await signIn('google', { token: await token('google', { sub: 'g9', email: 'g@example.com', email_verified: false, nonce: 'n' }, GOOGLE_IOS_CLIENT_ID), nonce: 'n' }),
      await signIn('apple', { token: '', nonce: '' }),
    ];
    for (const res of bad) { expect(res.ok).toBe(false); expect(hasSession(res)).toBe(false); }
    expect(await users('evil@example.com')).toEqual([]);
  });
});
