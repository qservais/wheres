import { env } from 'cloudflare:workers';
import { applyD1Migrations } from 'cloudflare:test';
import { beforeAll, describe, expect, it, vi } from 'vitest';
import { callAuth, getAuth, safeNext } from '../../src/auth/auth';
import { HttpError, requireCafeManager, requireRole, requireUser } from '../../src/auth/guards';
import { getDb } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { NOW, seedUser, seedWorld } from '../helpers/fixtures';

const ORIGIN = 'http://localhost:4321';
const ctx = (path: string, user: unknown) => ({ url: new URL(ORIGIN + path), locals: { user } as App.Locals });
const thrown = (fn: () => unknown): Response => {
  try { fn(); } catch (e) { if (e instanceof HttpError) return e.response; throw e; }
  throw new Error('aucune réponse levée');
};

beforeAll(async () => { await applyD1Migrations(env.DB, env.TEST_MIGRATIONS); });

const sent = new Map<string, string>(); // e-mail → URL du lien (sendMail écrit en console en dev)
vi.spyOn(console, 'info').mockImplementation((msg: string) => {
  const m = /\[mail:dev\] à (\S+)[\s\S]*?(http\S+magic-link\/verify\S+)/.exec(String(msg));
  if (m) sent.set(m[1], m[2]);
});
async function requestLink(email: string, ip: string, extra: object = {}) {
  const req = new Request(`${ORIGIN}/fr/connexion/`, { headers: { 'cf-connecting-ip': ip } });
  return callAuth(env, req, '/sign-in/magic-link', { email, callbackURL: '/fr/passport/', errorCallbackURL: '/fr/connexion/?erreur=lien', ...extra });
}
const lastToken = async (email: string) => new URL(sent.get(email)!).searchParams.get('token')!;
const verify = (token: string) => getAuth(env, ORIGIN).handler(new Request(
  `${ORIGIN}/api/auth/magic-link/verify?token=${token}&callbackURL=%2Ffr%2Fpassport%2F&errorCallbackURL=%2Ffr%2Fconnexion%2F%3Ferreur%3Dlien`,
));

describe('gardes', () => {
  it('sans session, /fr/passport/ redirige vers la connexion avec next', () => {
    const res = thrown(() => requireUser(ctx('/fr/passport/', null)));
    expect(res.status).toBe(303);
    expect(res.headers.get('location')).toBe('/fr/connexion/?next=%2Ffr%2Fpassport%2F');
  });

  it('un user sur /admin/ reçoit 403 ; editor/admin hiérarchisés', () => {
    expect(thrown(() => requireRole(ctx('/admin/', { id: 'u', role: 'user' }), 'admin')).status).toBe(403);
    expect(thrown(() => requireRole(ctx('/admin/', { id: 'e', role: 'editor' }), 'admin')).status).toBe(403);
    expect(requireRole(ctx('/admin/', { id: 'a', role: 'admin' }), 'editor').id).toBe('a');
  });

  it('requireCafeManager : 403 hors gestionnaire actif ou révoqué', async () => {
    const db = await seedWorld(2);
    await seedUser(db, 'm1');
    await db.insert(s.businessManagers).values([{ cafeId: 'k1', userId: 'm1', grantedAt: NOW }, { cafeId: 'k2', userId: 'm1', grantedAt: NOW, revokedAt: NOW }]).onConflictDoNothing();
    const c = ctx('/fr/owner/', { id: 'm1', role: 'user' });
    expect((await requireCafeManager(c, 'k1')).id).toBe('m1');
    await expect(requireCafeManager(c, 'k2')).rejects.toMatchObject({ response: { status: 403 } });
  });

  it('safeNext refuse les redirections externes', () => {
    expect(safeNext('/fr/favorites/')).toBe('/fr/favorites/');
    for (const bad of ['https://evil.example', '//evil.example', '/\\evil', '/\t/evil.example', '', null]) expect(safeNext(bad)).toBe('/fr/passport/');
  });
});

describe('lien magique', () => {
  it('lien valide → session en cookie HttpOnly; Secure; SameSite=Lax', async () => {
    expect((await requestLink('ok@example.com', '10.0.0.1')).status).toBe(200);
    const res = await verify(await lastToken('ok@example.com'));
    expect(res.status).toBe(302);
    expect(res.headers.get('location')).toContain('/fr/passport/');
    const cookie = res.headers.getSetCookie().find((c) => c.includes('session_token'))!;
    expect(cookie).toMatch(/HttpOnly/i);
    expect(cookie).toMatch(/Secure/i);
    expect(cookie).toMatch(/SameSite=Lax/i);
    const u = await getDb(env).query.user.findFirst({ where: (t, { eq }) => eq(t.email, 'ok@example.com') });
    expect(u?.role).toBe('user');
  });

  it('lien expiré (> 15 min) refusé, sans session', async () => {
    await requestLink('old@example.com', '10.0.0.2');
    const token = await lastToken('old@example.com');
    const row = await env.DB.prepare('SELECT identifier i, expires_at e, created_at c FROM verification ORDER BY created_at DESC LIMIT 1').first<{ i: string; e: number; c: number }>();
    expect(row!.i).not.toContain(token); // jeton stocké haché
    expect(row!.e - row!.c).toBeGreaterThanOrEqual(15 * 60 * 1000 - 1000);
    expect(row!.e - row!.c).toBeLessThanOrEqual(15 * 60 * 1000 + 1000);
    await env.DB.prepare('UPDATE verification SET expires_at = ? WHERE identifier = ?').bind(Date.now() - 1000, row!.i).run();
    const res = await verify(token);
    expect(res.headers.get('location')).toMatch(/erreur=lien|error=/);
    expect(res.headers.getSetCookie().some((c) => /session_token=[^;]+/.test(c) && !/Max-Age=0/i.test(c))).toBe(false);
  });

  it('limite à 5 requêtes/min/IP', async () => {
    const statuses = [];
    for (let i = 0; i < 6; i++) statuses.push((await requestLink(`rl${i}@example.com`, '10.0.0.9')).status);
    expect(statuses.slice(0, 5).every((st) => st === 200)).toBe(true);
    expect(statuses[5]).toBe(429);
  });

  it('le rôle ne peut pas être fixé à l’inscription', async () => {
    const res = await requestLink('x@example.com', '10.0.0.3', { role: 'admin' });
    expect(res.status).toBeLessThan(500);
    await verify(await lastToken('x@example.com'));
    const u = await getDb(env).query.user.findFirst({ where: (t, { eq }) => eq(t.email, 'x@example.com') });
    expect(u?.role).toBe('user');
  });
});
