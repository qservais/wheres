import { beforeEach, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { GET, POST } from '../../src/pages/api/reviews';
import { POST as block } from '../../src/pages/api/reviews/[id]/block';
import { POST as remove } from '../../src/pages/api/reviews/[id]/delete';
import { POST as report } from '../../src/pages/api/reviews/[id]/report';
import { callApp } from '../helpers/app';
import { NOW, seedUser, seedWorld } from '../helpers/fixtures';

let db: Db, ada: Awaited<ReturnType<typeof seedUser>>, zoe: typeof ada;
beforeEach(async () => {
  db = await seedWorld(3); await db.delete(s.user);
  [ada, zoe] = [await seedUser(db, 'ada'), await seedUser(db, 'zoe')];
  await db.update(s.cafes).set({ tags: ['matcha'] });
  await db.insert(s.visits).values({ id: 'v1', userId: 'ada', cafeId: 'k1', visitedOn: '2026-03-01', confirmation: 'confirmed', createdAt: NOW });
  await db.insert(s.reviews).values({ id: 'r1', cafeId: 'k1', userId: 'ada', body: 'Très bon.', tags: ['espresso'], createdAt: NOW, updatedAt: NOW });
});
const read = (user?: unknown, cafe = 'k1') => callApp(GET, { user, query: `?cafeId=${cafe}` }).then((r) => r.body);

it('formulaire d’avis : droit, longueur, étiquettes proposées et le choix déjà fait ; rien pour un invité', async () => {
  const mine = await read(ada);
  expect(mine).toMatchObject({ signedIn: true, labels: { espresso: 'Bon espresso' }, mine: { id: 'r1' }, form: { canWrite: true, max: 280 } });
  expect(mine.form.groups[0]).toEqual({ name: 'À boire', tags: [{ tag: 'espresso', label: 'Bon espresso' }, { tag: 'matcha', label: 'Bon matcha' }] });
  const hers = await read(zoe);
  expect(hers).toMatchObject({ signedIn: true, mine: null, form: { canWrite: false } });
  expect(hers.form.groups[0].tags.map((t: any) => t.tag)).toEqual(['matcha']);
  const guest = await read();
  expect(guest).toMatchObject({ signedIn: false, mine: null, form: null, reviews: [{ id: 'r1', author: 'Membre', handle: null }] });
  for (const x of [guest, hers]) expect(JSON.stringify(x)).not.toContain('ada');
  await db.update(s.cafes).set({ status: 'draft' });
  expect((await read(ada)).form).toBeNull();
});

it('supprimer, bloquer, signaler : refus en JSON, invité 401, panne 503', async () => {
  const on = (route: unknown, o: object) => callApp(route, { params: { id: 'r1' }, form: {}, ...o });
  expect(await on(remove, { user: zoe })).toMatchObject({ status: 404, body: { error: 'Avis introuvable.' } });
  expect(await on(remove, { user: zoe, html: true })).toMatchObject({ status: 404, text: 'Avis introuvable.' });
  expect(await on(block, { user: ada })).toMatchObject({ status: 422, body: { error: expect.any(String) } });
  for (const route of [remove, block, POST]) { expect((await on(route, {})).status).toBe(401); expect((await on(route, { down: true })).status).toBe(503); }
  expect((await on(report, { down: true })).status).toBe(503);
  expect((await read(zoe)).reviews).toHaveLength(1);
  expect((await on(block, { user: zoe })).body).toEqual({ blocked: true });
  expect((await read(zoe)).reviews).toEqual([]);
});
