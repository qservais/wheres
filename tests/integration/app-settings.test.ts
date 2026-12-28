import { env } from 'cloudflare:workers';
import { eq } from 'drizzle-orm';
import { beforeEach, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { callAuth, getAuth } from '../../src/auth/auth';
import { GET, POST } from '../../src/pages/api/me/settings';
import { POST as remove } from '../../src/pages/api/account/delete';
import { callApp, cookieJar } from '../helpers/app';
import { apiCtx, NOW, seedUser, seedWorld } from '../helpers/fixtures';

let db: Db, ada: Awaited<ReturnType<typeof seedUser>>, zoe: typeof ada;
beforeEach(async () => { db = await seedWorld(3); await db.delete(s.user); [ada, zoe] = [await seedUser(db, 'ada'), await seedUser(db, 'zoe')]; });
const row = async (id: string) => (await db.select().from(s.user).where(eq(s.user.id, id)).get())!;

it('réglages : seul le champ envoyé change, et la réponse est la lecture', async () => {
  const cookies = cookieJar(), send = (form: Record<string, string>) => callApp(POST, { user: ada, form, cookies });
  expect((await send({ emailRecap: 'on', visitQuestions: 'off', friendsHideVisits: 'on' })).body).toMatchObject({ signedIn: true, emailRecap: true, visitQuestions: false, friendsHideVisits: true });
  const r = await send({ handle: 'Ada-L', publicName: '  Ada   L. ', lang: 'nl' });
  expect(r.body).toMatchObject({ handle: 'ada-l', publicName: 'Ada L.', lang: 'nl', emailRecap: true, visitQuestions: false, friendsHideVisits: true });
  expect(r.res.headers.get('cache-control')).toBe('private, no-store');
  expect((await send({ profilePublic: 'on' })).body).toMatchObject({ profilePublic: true, rankingOptIn: false, profileUrl: '/fr/membres/ada-l/' });
  expect((await send({ publicName: '' })).body.publicName).toBeNull();
  expect(await callApp(GET, { user: ada, cookies }).then((x) => x.body)).toEqual((await send({ lang: 'nl' })).body);
  expect(await row('zoe')).toMatchObject({ handle: null, emailRecap: false, lang: 'fr' });
});

it('réglages de l’appareil : dans ses cookies, liés au membre', async () => {
  const cookies = cookieJar(), send = (form: Record<string, string>, user = ada) => callApp(POST, { user, form, cookies }).then((r) => r.body.device);
  expect(await send({ dhab: 'off', manies: 'off' })).toEqual({ dhab: false, dhabSince: null, manies: false, pres: true });
  expect(await send({ since: 'zero' })).toMatchObject({ dhab: false, dhabSince: expect.stringMatching(/^\d{4}-\d\d-\d\d$/) });
  expect(await send({ since: 'tout', dhab: 'on' })).toMatchObject({ dhab: true, dhabSince: null, manies: false });
  expect(await callApp(GET, { user: zoe, cookies }).then((r) => r.body.device)).toEqual({ dhab: true, dhabSince: null, manies: true, pres: true });
});

it('réglages refusés : rien d’écrit, le message de la page ; cacher ses passages tient quand même', async () => {
  await db.update(s.user).set({ handle: 'pris' }).where(eq(s.user.id, 'zoe'));
  const send = (form: Record<string, string>) => callApp(POST, { user: ada, form });
  expect(await send({ handle: 'pris', publicName: 'Ada' })).toMatchObject({ status: 409, body: { error: 'Ce pseudo est déjà pris.' } });
  expect(await send({ publicName: 'x'.repeat(41) })).toMatchObject({ status: 422 });
  expect(await send({ lang: 'de', emailRecap: 'on' })).toMatchObject({ status: 422, body: { error: 'Langue inconnue.' } });
  expect(await row('ada')).toMatchObject({ handle: null, publicName: null, lang: 'fr', emailRecap: false });
  expect((await send({ profilePublic: 'on', friendsHideVisits: 'on' })).status).toBe(422);
  expect(await row('ada')).toMatchObject({ profilePublic: false, friendsHideVisits: true });
});

it('débloquer : son propre blocage seulement', async () => {
  await db.insert(s.userBlocks).values([{ blockerId: 'ada', blockedId: 'zoe', createdAt: NOW }, { blockerId: 'zoe', blockedId: 'ada', createdAt: NOW }]);
  expect((await callApp(POST, { user: ada, form: { unblock: 'zoe' } })).body.blocked).toEqual([]);
  expect((await db.select().from(s.userBlocks)).map((b) => b.blockerId)).toEqual(['zoe']);
});

it('réglages et suppression : invité 401, panne de session 503', async () => {
  for (const route of [POST, remove]) {
    expect((await callApp(route, { form: { lang: 'nl' } })).status).toBe(401);
    expect(await callApp(route, { form: { lang: 'nl' }, down: true })).toMatchObject({ status: 503, body: { error: 'indisponible' } });
  }
});

it('supprimer son compte : connexion récente exigée, en JSON comme en page', async () => {
  expect(await callApp(remove, { user: ada, form: {}, age: 25 })).toMatchObject({ status: 403, body: { error: 'confirmer' } });
  expect(await callApp(remove, { user: ada, form: {}, age: 25, html: true })).toMatchObject({ status: 303, location: expect.stringContaining('erreur=confirmer') });
  expect(await row('ada')).toBeTruthy();
  expect(await callApp(remove, { user: ada, form: {}, age: 1 })).toMatchObject({ status: 200, body: { deleted: true } });
  expect([await row('ada'), !!(await row('zoe'))]).toEqual([undefined, true]);
  expect(await callApp(remove, { user: zoe, form: {}, html: true })).toMatchObject({ status: 303, location: '/fr/?compte=supprime' });
});

it('supprimer son compte : `who` d’un autre compte refusé, rien d’effacé ; le bon ou aucun passe', async () => {
  const [un, deux] = [await seedUser(db, 'membre-numero-1'), await seedUser(db, 'autre-numero-2')];
  const send = async (user: typeof un, body: object) => {
    const ctx = apiCtx(new Request('https://wheres.coffee/api/account/delete/', { method: 'POST', body: JSON.stringify(body), headers: { 'content-type': 'application/json', accept: 'application/json' } }), user);
    ctx.locals.sessionStart = new Date();
    const res = await (remove as (c: unknown) => Promise<Response>)(ctx);
    return [res.status, await res.json()];
  };
  expect(await send(deux, { who: 'membre-n' })).toEqual([409, { error: 'autre_compte' }]);
  expect(await send(deux, { who: '' })).toEqual([409, { error: 'autre_compte' }]);
  expect(await row(deux.id)).toBeTruthy();
  expect(await send(un, { who: 'membre-n' })).toEqual([200, { deleted: true }]);
  expect(await send(deux, {})).toEqual([200, { deleted: true }]);
});

it('connexion par code et déconnexion : les routes de Better Auth suffisent à l’app, avec l’en-tête Origin', async () => {
  const O = 'http://localhost:4321', demo = { ...env, DEMO_EMAIL: 'demo@example.com', DEMO_CODE: '123456' }, ip = { headers: { 'cf-connecting-ip': '10.9.0.1' } };
  const at = new Request(`${O}/x`, ip);
  await callAuth(demo, at, '/email-otp/send-verification-otp', { email: 'demo@example.com', type: 'sign-in' });
  const signed = await callAuth(demo, at, '/sign-in/email-otp', { email: 'demo@example.com', otp: '123456' });
  const cookie = signed.headers.getSetCookie().map((c) => c.split(';')[0]).join('; ');
  const post = (headers: Record<string, string>) => getAuth(demo, O).handler(new Request(`${O}/api/auth/sign-out`, { method: 'POST', headers: { cookie, 'content-type': 'application/json', ...headers }, body: '{}' }));
  const session = async () => (await getAuth(demo, O).api.getSession({ headers: new Headers({ cookie }) }))?.user.email ?? null;
  expect(await session()).toBe('demo@example.com');
  expect((await post({})).status).toBe(403);
  expect(await session()).toBe('demo@example.com');
  const out = await post({ origin: O });
  expect([out.status, await out.json(), await session()]).toEqual([200, { success: true }, null]);
});
