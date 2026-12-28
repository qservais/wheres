import { eq } from 'drizzle-orm';
import { beforeEach, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { GET as form } from '../../src/pages/api/contributions/form';
import { POST as withdraw } from '../../src/pages/api/contributions/retirer';
import { callApp } from '../helpers/app';
import { NOW, seedUser, seedWorld } from '../helpers/fixtures';

let db: Db, ada: Awaited<ReturnType<typeof seedUser>>, zoe: typeof ada;
beforeEach(async () => { db = await seedWorld(3); await db.delete(s.user); await db.delete(s.contributions); [ada, zoe] = [await seedUser(db, 'ada'), await seedUser(db, 'zoe')]; });

it('formulaire : la fiche, les sujets et les mots de la page ; rien d’une fiche invisible', async () => {
  await db.update(s.cafes).set({ tags: ['terrasse'] }).where(eq(s.cafes.id, 'k1'));
  await db.insert(s.openingHours).values({ cafeId: 'k1', weekday: 0, opens: '08:00', closes: '17:00', source: 'x', verifiedAt: NOW }).onConflictDoNothing();
  const { body, res } = await callApp(form, { query: '?cafe=k1' });
  expect(body).toMatchObject({ cafe: { id: 'k1', name: 'Café 1', hours: [{ weekday: 0, opens: '08:00', closes: '17:00' }] }, texts: { days: 'Quels jours sont à corriger ?' } });
  expect(body.kinds.map((k: any) => k.kind)).toEqual(['hours', 'exception', 'closure', 'address', 'attribute', 'photo', 'other']);
  expect(body.attributes.filter((a: any) => a.present)).toEqual([{ id: 'terrasse', label: 'Terrasse', present: true }]);
  expect(res.headers.get('cache-control')).toBe('public, s-maxage=300');
  expect((await callApp(form)).body).toMatchObject({ cafe: null, attributes: [], kinds: [{ kind: 'new_place' }] });
  await db.update(s.cafes).set({ status: 'draft' }).where(eq(s.cafes.id, 'k2'));
  for (const id of ['k2', 'inconnu']) expect(await callApp(form, { query: `?cafe=${id}` })).toMatchObject({ status: 404, body: { error: 'not_found' } });
});

it('retirer : la sienne, encore ouverte, une fois ; la page garde sa redirection', async () => {
  const add = (id: string) => db.insert(s.contributions).values({ id, clientKey: id, userId: 'ada', cafeId: 'k1', kind: 'other', payload: { text: 'Bonjour' }, createdAt: NOW });
  await add('c1'); await add('c2');
  const send = (o: object) => callApp(withdraw, { form: { id: 'c1' }, ...o });
  expect((await send({})).status).toBe(401);
  expect((await send({ down: true })).status).toBe(503);
  expect(await send({ user: zoe })).toMatchObject({ status: 409, body: { error: expect.any(String) } });
  expect((await send({ user: ada })).body).toEqual({ withdrawn: true });
  expect((await send({ user: ada })).status).toBe(409);
  expect((await callApp(withdraw, { user: ada, form: { id: 'c2' }, html: true })).location).toBe('/fr/profil/contributions/?retrait=ok');
});
