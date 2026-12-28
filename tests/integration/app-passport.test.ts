import { eq } from 'drizzle-orm';
import { beforeEach, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { GET as document } from '../../src/pages/api/me/document';
import { POST as past } from '../../src/pages/api/visits/past';
import { POST as setDate } from '../../src/pages/api/visits/[id]/date';
import { callApp } from '../helpers/app';
import { NOW, seedUser, seedWorld } from '../helpers/fixtures';

let db: Db, ada: Awaited<ReturnType<typeof seedUser>>, zoe: typeof ada;
beforeEach(async () => {
  db = await seedWorld(6); await db.delete(s.user);
  [ada, zoe] = [await seedUser(db, 'ada'), await seedUser(db, 'zoe')];
  const v = { cafeId: 'k1', createdAt: NOW, confirmation: 'declared' as const };
  await db.insert(s.visits).values([{ ...v, id: 'v1', userId: 'ada', visitedOn: '2026-03-01' }, { ...v, id: 'v2', userId: 'ada', visitedOn: '2026-03-02' }, { ...v, id: 'v3', userId: 'ada', cafeId: 'k2', visitedOn: '2026-03-03', confirmation: 'confirmed' }]);
});

it('mon document : le titulaire seul ; invité sans rien', async () => {
  const { body, res } = await callApp(document, { user: { ...ada, name: 'Ada Marie-Rose Lové' } });
  expect(body).toMatchObject({ signedIn: true, handle: null, given: 'Ada', surname: 'Marie-Rose Lové', signature: 'Ada Marie-Rose Lové', city: 'Liège', stickers: expect.any(Number), since: '2026-12-20' });
  expect(body.memberNo).toMatch(/^\d{4} \d{4}$/);
  expect(body.mrz.map((l: string) => l.length)).toEqual([44, 44]);
  expect(body.mrz[0]).toMatch(/^P<WOFFEE<MARIE<ROSE<LOVE<<ADA</);
  expect(res.headers.get('cache-control')).toBe('private, no-store');
  expect((await callApp(document, { user: { ...zoe, name: '' } })).body).toMatchObject({ given: null, surname: null, city: null });
  expect((await callApp(document)).body).toEqual({ signedIn: false });
  expect(JSON.stringify(body)).not.toContain('"ada"');
});

it('dater un passage en JSON : le sien, pas confirmé, pas en double ; la page garde sa redirection', async () => {
  const on = (id: string, visitedOn: string, o = {}) => callApp(setDate, { user: ada, params: { id }, form: { visitedOn }, ...o });
  expect(await on('v1', '2026-02-10')).toMatchObject({ status: 200, body: { visitedOn: '2026-02-10' } });
  for (const [id, d] of [['v1', '2026-03-02'], ['v1', '2999-01-01'], ['v1', ''], ['v3', '2026-02-11']]) expect(await on(id, d)).toMatchObject({ status: 422, body: { error: 'date', message: expect.stringContaining('Date pas changée') } });
  expect(await on('v1', '2026-02-12', { user: zoe })).toMatchObject({ status: 404, body: { error: 'not_found' } });
  expect((await on('v1', '2026-02-12', { user: null })).status).toBe(401);
  expect((await on('v1', '2026-02-12', { user: null, down: true })).status).toBe(503);
  expect((await db.select().from(s.visits).where(eq(s.visits.id, 'v1')).get())!.visitedOn).toBe('2026-02-10');
  expect((await on('v1', '2999-01-01', { html: true })).location).toBe('/fr/passport/journal/?erreur=date');
});

it('souvenirs : les stickers gagnés sont nommés', async () => {
  const { body } = await callApp(past, { user: zoe, form: { cafeId: ['k1', 'k2', 'k3', 'k4', 'k5'] } });
  expect(body.added).toBe(5);
  expect(body.newBadges.length).toBeGreaterThan(0);
  expect(body.stickers.map((x: any) => x.id)).toEqual(body.newBadges);
  for (const x of body.stickers) expect(x).toMatchObject({ name: expect.any(String), description: expect.any(String), family: expect.any(String) });
});
