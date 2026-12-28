import { eq } from 'drizzle-orm';
import { beforeEach, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { GET as ranking } from '../../src/pages/api/leaderboard';
import { GET as member } from '../../src/pages/api/members/[handle]';
import { callApp } from '../helpers/app';
import { NOW, seedUser, seedWorld } from '../helpers/fixtures';

let db: Db, ada: Awaited<ReturnType<typeof seedUser>>, zoe: typeof ada;
const open = (id: string, set: object) => db.update(s.user).set(set).where(eq(s.user.id, id));
beforeEach(async () => {
  db = await seedWorld(3); await db.delete(s.user);
  [ada, zoe] = [await seedUser(db, 'ada'), await seedUser(db, 'zoe')];
  await open('ada', { handle: 'lea-cafe', profilePublic: true, rankingOptIn: true, name: 'Nom Privé' });
  await db.insert(s.visits).values([
    { id: 'v1', userId: 'ada', cafeId: 'k1', visitedOn: '2026-03-01', confirmation: 'confirmed', notePrivate: 'secret-note', createdAt: NOW },
    { id: 'v2', userId: 'ada', cafeId: 'k2', visitedOn: '2026-03-02', confirmation: 'declared', createdAt: NOW },
  ]);
  await db.insert(s.reviews).values({ id: 'r1', cafeId: 'k1', userId: 'ada', body: 'Très bon.', tags: [], createdAt: NOW, updatedAt: NOW });
});
const page = (user?: unknown, handle = 'lea-cafe') => callApp(member, { user, params: { handle } });

it('page d’un membre : ce que montre la page publique, sans note, date de passage, nom ni identifiant', async () => {
  const guest = await page();
  expect(guest.body).toMatchObject({ signedIn: false, handle: 'lea-cafe', rank: 1, cafes: 1, friend: null, stamps: [{ name: 'Café 1' }], reviews: [{ id: 'r1', body: 'Très bon.' }] });
  for (const priv of ['secret-note', '2026-03-0', 'Nom Privé', 'ada', '@example', 'Café 2']) expect(guest.text).not.toContain(priv);
  expect(guest.res.headers.get('cache-control')).toBe('private, no-store');
  expect((await page(zoe)).body).toMatchObject({ signedIn: true, friend: { state: 'none', id: null } });
  expect((await page(ada)).body.friend.state).toBe('self');
});

it('profil privé, sans pseudo ou inconnu : le même 404 ; hors classement : pas de rang ; auteur bloqué : pas d’avis', async () => {
  await open('ada', { rankingOptIn: false });
  expect((await page()).body.rank).toBeNull();
  await db.insert(s.userBlocks).values({ blockerId: 'zoe', blockedId: 'ada', createdAt: NOW });
  expect((await page(zoe)).body).toMatchObject({ friend: { state: 'blocked' }, reviews: [] });
  expect((await page()).body.reviews).toHaveLength(1);
  await open('ada', { profilePublic: false });
  for (const h of ['lea-cafe', 'personne', '']) expect(await page(zoe, h)).toMatchObject({ status: 404, body: { error: 'not_found' } });
});

it('être bloqué par l’autre ne se voit pas', async () => {
  const before = (await page(zoe)).body;
  await db.insert(s.userBlocks).values({ blockerId: 'ada', blockedId: 'zoe', createdAt: NOW });
  expect((await page(zoe)).body).toEqual(before);
});

it('lien d’amitié : son identifiant ne sort que pour une demande reçue, à accepter ou refuser', async () => {
  const link = { id: 'lien', toHandle: 'x', createdAt: NOW }, friend = async () => (await page(zoe)).body.friend;
  await db.insert(s.friendships).values({ ...link, fromId: 'ada', toId: 'zoe' });
  expect(await friend()).toEqual({ state: 'in', id: 'lien' });
  await db.update(s.friendships).set({ acceptedAt: NOW });
  expect(await friend()).toEqual({ state: 'friends', id: null });
  await db.update(s.friendships).set({ fromId: 'zoe', toId: 'ada', acceptedAt: null });
  expect(await friend()).toEqual({ state: 'out', id: null });
});

it('classement : participants seulement, lien si le profil est public, ma place, ville ou mois', async () => {
  const get = (user?: unknown, query = '') => callApp(ranking, { user, query }).then((r) => r.body);
  expect(await get()).toMatchObject({ signedIn: false, period: 'all', city: null, me: null, rows: [{ rank: 1, handle: 'lea-cafe', cafes: 1, url: '/fr/membres/lea-cafe/', me: false }] });
  expect(await get(ada)).toMatchObject({ signedIn: true, rows: [{ me: true }], me: { rank: 1, cafes: 1, rankingOptIn: true, url: '/fr/membres/lea-cafe/', next: null } });
  await db.insert(s.visits).values({ id: 'v3', userId: 'zoe', cafeId: 'k1', visitedOn: '2026-03-01', confirmation: 'confirmed', createdAt: NOW });
  const hers = await get(zoe);
  expect(hers.rows).toHaveLength(1); // elle ne participe pas : elle seule lit son rang
  expect(hers.me).toMatchObject({ cafes: 1, rankingOptIn: false, url: null, next: null });
  await open('ada', { profilePublic: false });
  expect((await get()).rows[0].url).toBeNull();
  expect(await get(ada, '?periode=mois&ville=liege')).toMatchObject({ period: 'month', city: null, rows: [] });
  expect(await get(ada, '?ville=liege')).toMatchObject({ period: 'all', city: 'liege' });
  expect(await get(ada, '?ville=inconnue')).toMatchObject({ city: null });
});
