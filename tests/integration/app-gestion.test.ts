import { eq } from 'drizzle-orm';
import { reset } from 'cloudflare:test';
import { beforeEach, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { GET as list, POST as decide } from '../../src/pages/api/gestion/contributions';
import { GET as detail } from '../../src/pages/api/gestion/contributions/[id]';
import { GET as history } from '../../src/pages/api/gestion/historique';
import { callApp } from '../helpers/app';
import { NOW, seedUser, seedWorld } from '../helpers/fixtures';

let db: Db, boss: Awaited<ReturnType<typeof seedUser>>, ada: typeof boss;
beforeEach(async () => {
  await reset(); db = await seedWorld(2);
  [boss, ada] = [await seedUser(db, 'boss', 'admin'), await seedUser(db, 'ada')];
  const base = { userId: 'ada', cafeId: 'k1', kind: 'attribute' as const, payload: { attribute: 'terrasse', value: 'yes' }, createdAt: NOW };
  await db.insert(s.contributions).values([{ ...base, id: 'c1', clientKey: 'cle-0001', before: 'no' }, { ...base, id: 'c2', clientKey: 'cle-0002', before: 'no', userId: 'boss' }]);
});
const send = (user: unknown, form: Record<string, string>, more = {}) => callApp(decide, { user, form, ...more });

it('rien sans le rôle administrateur : 401, 404 à un membre ou un éditeur, 503 en panne', async () => {
  for (const [route, params] of [[list, {}], [detail, { id: 'c1' }], [history, {}]] as const) {
    expect((await callApp(route, { params })).status).toBe(401);
    expect((await callApp(route, { params, down: true })).status).toBe(503);
    for (const user of [ada, { ...ada, role: 'editor' }]) expect(await callApp(route, { params, user })).toMatchObject({ status: 404, text: '' });
    const ok = await callApp(route, { params, user: boss });
    expect([ok.status, ok.res.headers.get('cache-control')]).toEqual([200, 'private, no-store']);
    expect(ok.text).not.toMatch(/ada|@example/); // aucun membre nommé
  }
  expect((await send(ada, { id: 'c1', action: 'refuse', raison: 'non' })).status).toBe(404);
  expect((await send(null, { id: 'c1', action: 'refuse', raison: 'non' }, { down: true })).status).toBe(503);
  expect((await callApp(detail, { params: { id: 'inconnue' }, user: boss })).status).toBe(404);
});

it('file, détail, décision, historique', async () => {
  const queue = (await callApp(list, { user: boss })).body;
  expect(queue).toMatchObject({ total: 2, contributions: [{ name: 'Café 1', kindLabel: 'Équipement ou spécialité', reports: 2, conflict: false, photo: false }] });
  expect((await callApp(list, { user: boss, query: '?statut=accepted' })).body).toMatchObject({ total: 0, active: { statut: 'accepted' }, contributions: [] });
  const one = (await callApp(detail, { user: boss, params: { id: 'c1' } })).body;
  expect(one).toMatchObject({ id: 'c1', cafe: { id: 'k1' }, author: { accepted: 0 }, rows: [{ label: 'Terrasse', changed: true }], twins: [{ id: 'c2', same: true, open: true }], decision: { confirm: false, blocked: null, actions: ['accept', 'correct', 'refuse', 'duplicate'] }, next: null });
  expect((await callApp(detail, { user: boss, params: { id: 'c1' }, age: 25 })).body.decision.confirm).toBe(true);
  expect(await send(boss, { id: 'c1', action: 'accept', source: 'appelé' }, { age: 25 })).toMatchObject({ status: 403, body: { error: 'confirmer' } });
  expect(await send(boss, { id: 'c1', action: 'accept' })).toMatchObject({ status: 422, body: { error: expect.any(String) } });
  expect((await send(boss, { id: 'c1', action: 'accept', source: 'appelé', avec: 'c2' })).body).toEqual({ message: 'Validé.' });
  expect((await db.select().from(s.cafes).where(eq(s.cafes.id, 'k1')).get())!.tags).toContain('terrasse');
  expect((await callApp(detail, { user: boss, params: { id: 'c1' } })).body).toMatchObject({ status: 'accepted', source: 'appelé', history: [{ action: 'Validée', by: 'toi' }], decision: { actions: ['undo'] } });
  const log = (await callApp(history, { user: boss })).body;
  expect(log.decisions).toHaveLength(2);
  expect(log).toMatchObject({ next: null, decisions: expect.arrayContaining([expect.objectContaining({ id: 'c1', action: 'Validée', by: 'toi', name: 'Café 1' })]) });
});
