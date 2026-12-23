import { env } from 'cloudflare:workers';
import { applyD1Migrations } from 'cloudflare:test';
import { beforeAll, describe, expect, it, vi } from 'vitest';
import { callAuth } from '../../src/auth/auth';
import { getDb } from '../../src/db/client';

const ORIGIN = 'http://localhost:4321';

beforeAll(async () => { await applyD1Migrations(env.DB, env.TEST_MIGRATIONS); });

const sent = new Map<string, string>(); // e-mail → dernier code (sendMail écrit en console en dev)
vi.spyOn(console, 'info').mockImplementation((msg: string) => {
  const m = /\[mail:dev\] à (\S+) — Ton code Where's Coffee\? : (\S+)\n/.exec(String(msg));
  if (m) sent.set(m[1], m[2]);
});

// Une IP par appel par défaut : le limiteur (15/min/IP sur ces chemins) a son propre test.
let n = 0;
const call = (path: string, body: object, ip = `10.1.0.${++n}`) =>
  callAuth(env, new Request(`${ORIGIN}/fr/connexion/`, { headers: { 'cf-connecting-ip': ip } }), path, body);
const requestCode = (email: string, ip?: string) => call('/email-otp/send-verification-otp', { email, type: 'sign-in' }, ip);
const signIn = (email: string, otp: string, extra: object = {}) => call('/sign-in/email-otp', { email, otp, ...extra });
const errorCode = async (res: Response) => ((await res.json()) as { code?: string }).code;
const hasSession = (res: Response) => res.headers.getSetCookie().some((c) => /session_token=[^;]+/.test(c) && !/Max-Age=0/i.test(c));
const findUser = (email: string) => getDb(env).query.user.findFirst({ where: (t, { eq }) => eq(t.email, email) });
const wrong = (code: string) => (code === '000000' ? '111111' : '000000');

describe('code e-mail (connexion dans l’app)', () => {
  it('demande → e-mail avec un code à 6 chiffres, stocké haché, valable 10 min', async () => {
    expect((await requestCode('code@example.com')).status).toBe(200);
    const code = sent.get('code@example.com')!;
    expect(code).toMatch(/^\d{6}$/);
    const row = await env.DB.prepare("SELECT value v, expires_at e, created_at c FROM verification WHERE identifier = 'sign-in-otp-code@example.com'").first<{ v: string; e: number; c: number }>();
    expect(row!.v).not.toContain(code);
    expect(Math.abs(row!.e - row!.c - 10 * 60 * 1000)).toBeLessThanOrEqual(1000);
  });

  it('bon code → compte créé à la première connexion, session en cookie HttpOnly; Secure; SameSite=Lax', async () => {
    expect(await findUser('new@example.com')).toBeUndefined();
    await requestCode('new@example.com');
    const res = await signIn('new@example.com', sent.get('new@example.com')!);
    expect(res.status).toBe(200);
    const cookie = res.headers.getSetCookie().find((c) => c.includes('session_token'))!;
    expect(cookie).toMatch(/HttpOnly/i);
    expect(cookie).toMatch(/Secure/i);
    expect(cookie).toMatch(/SameSite=Lax/i);
    const u = await findUser('new@example.com');
    expect(u?.role).toBe('user');
    expect(u?.emailVerified).toBe(true);
  });

  it('mauvais code refusé sans session ; le bon marche ensuite, une seule fois', async () => {
    await requestCode('once@example.com');
    const code = sent.get('once@example.com')!;
    const bad = await signIn('once@example.com', wrong(code));
    expect(bad.status).toBe(400);
    expect(hasSession(bad)).toBe(false);
    expect(await errorCode(bad)).toBe('INVALID_OTP');
    expect(await findUser('once@example.com')).toBeUndefined();
    expect((await signIn('once@example.com', code)).status).toBe(200);
    const again = await signIn('once@example.com', code);
    expect(again.status).toBe(400);
    expect(hasSession(again)).toBe(false);
  });

  it('3 essais ratés : le code est grillé, même le bon ne passe plus', async () => {
    await requestCode('tries@example.com');
    const code = sent.get('tries@example.com')!;
    for (let i = 0; i < 3; i++) expect((await signIn('tries@example.com', wrong(code))).status).toBe(400);
    const res = await signIn('tries@example.com', code);
    expect(res.status).toBe(403);
    expect(await errorCode(res)).toBe('TOO_MANY_ATTEMPTS');
    expect(hasSession(res)).toBe(false);
  });

  it('code expiré refusé', async () => {
    await requestCode('old@example.com');
    await env.DB.prepare("UPDATE verification SET expires_at = ? WHERE identifier = 'sign-in-otp-old@example.com'").bind(Date.now() - 1000).run();
    const res = await signIn('old@example.com', sent.get('old@example.com')!);
    expect(res.status).toBe(400);
    expect(await errorCode(res)).toBe('OTP_EXPIRED');
    expect(hasSession(res)).toBe(false);
  });

  it('un nouveau code remplace l’ancien', async () => {
    await requestCode('twice@example.com');
    const first = sent.get('twice@example.com')!;
    await requestCode('twice@example.com');
    const second = sent.get('twice@example.com')!;
    if (first !== second) expect((await signIn('twice@example.com', first)).status).toBe(400);
    expect((await signIn('twice@example.com', second)).status).toBe(200);
  });

  it('même réponse que l’adresse ait un compte ou non', async () => {
    const known = await requestCode('new@example.com');
    const unknown = await requestCode('nobody@example.com');
    expect(known.status).toBe(200);
    expect(await known.text()).toBe(await unknown.text());
  });

  it('le rôle ne peut pas être fixé à la première connexion', async () => {
    await requestCode('x@example.com');
    const res = await signIn('x@example.com', sent.get('x@example.com')!, { role: 'admin' });
    expect(res.status).toBeLessThan(500);
    expect((await findUser('x@example.com'))?.role ?? 'user').toBe('user');
  });

  it('seul le code de connexion part par e-mail (pas de mot de passe oublié)', async () => {
    sent.delete('new@example.com');
    expect((await call('/email-otp/request-password-reset', { email: 'new@example.com' })).status).toBe(404); // endpoint fermé (disabledPaths)
    expect((await call('/email-otp/send-verification-otp', { email: 'new@example.com', type: 'email-verification' })).status).toBe(200);
    expect(sent.has('new@example.com')).toBe(false);
  });

  it('par IP : une tablée de dix reçoit ses codes et les valide dans la même minute ; au-delà de 15, on attend', async () => {
    const ip = '10.1.9.9', codes: number[] = [], entered: number[] = [];
    for (let i = 0; i < 10; i++) {
      codes.push((await requestCode(`table${i}@example.com`, ip)).status);
      entered.push((await call('/sign-in/email-otp', { email: `table${i}@example.com`, otp: sent.get(`table${i}@example.com`)! }, ip)).status);
    }
    expect([...codes, ...entered].every((st) => st === 200)).toBe(true);
    const more = [];
    for (let i = 0; i < 6; i++) more.push((await requestCode(`rl${i}@example.com`, ip)).status);
    expect(more).toEqual([200, 200, 200, 200, 200, 429]);
  });

  it('par adresse : 5 codes par heure ; la 6e demande répond pareil, n’envoie rien et ne rend pas 3 essais de plus', async () => {
    const replies = [];
    for (let i = 0; i < 5; i++) replies.push(await (await requestCode('vise@example.com')).text());
    const fifth = sent.get('vise@example.com')!;
    sent.delete('vise@example.com');
    const row = () => env.DB.prepare("SELECT id, value FROM verification WHERE identifier = 'sign-in-otp-vise@example.com'").first();
    const stored = await row();
    const sixth = await requestCode('vise@example.com');
    expect([sixth.status, await sixth.text()]).toEqual([200, replies[0]]);
    expect(new Set(replies).size).toBe(1);
    expect(sent.has('vise@example.com')).toBe(false);
    expect(await row()).toEqual(stored); // aucun nouveau code tiré : le dernier reçu marche encore
    expect(hasSession(await signIn('vise@example.com', fifth))).toBe(true);
  });

  it('compte de démonstration (revue des stores) : code fixe sans e-mail, pour cette seule adresse', async () => {
    // Autre origine : une instance Better Auth neuve, construite avec les deux secrets.
    const demoEnv = { ...env, DEMO_EMAIL: 'demo@example.com', DEMO_CODE: '424242' };
    const demo = (path: string, body: object) =>
      callAuth(demoEnv, new Request('http://127.0.0.1:4321/fr/connexion/', { headers: { 'cf-connecting-ip': `10.2.0.${++n}` } }), path, body);
    expect((await demo('/email-otp/send-verification-otp', { email: 'demo@example.com', type: 'sign-in' })).status).toBe(200);
    expect(sent.has('demo@example.com')).toBe(false);
    expect(hasSession(await demo('/sign-in/email-otp', { email: 'demo@example.com', otp: '424242' }))).toBe(true);
    await demo('/email-otp/send-verification-otp', { email: 'autre@example.com', type: 'sign-in' });
    expect(sent.get('autre@example.com')).toMatch(/^\d{6}$/);
    expect(hasSession(await demo('/sign-in/email-otp', { email: 'autre@example.com', otp: '424242' }))).toBe(sent.get('autre@example.com') === '424242');
  });
});
