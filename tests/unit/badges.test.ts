import { and, eq } from 'drizzle-orm';
import { beforeEach, describe, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { evaluateBadges } from '../../src/domain/badges';
import { addVisit, listVisits } from '../../src/domain/collection';
import { LIEGE, NOW, seedUser, seedWorld } from '../helpers/fixtures';

let db: Db;
beforeEach(async () => {
  db = await seedWorld(12);
  for (const u of ['u1', 'u2', 'u3', 'u4', 'u5', 'u6', 'u7']) await seedUser(db, u);
});

const badgeRows = (userId: string) => db.select().from(s.userBadges).where(eq(s.userBadges.userId, userId));
const day = (n: number) => `2026-11-${String(n).padStart(2, '0')}`;

describe('badges v1', () => {
  it('3 visites du même café : 1 café, 3 visites, un seul First Sip (Review Focus 1)', async () => {
    for (const d of [1, 2, 3]) {
      await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: day(d) });
      await evaluateBadges(db, 'u1');
    }
    const r = await evaluateBadges(db, 'u1');
    expect(await listVisits(db, 'u1')).toHaveLength(3);
    expect(r.progress['espresso-explorer'].current).toBe(1);
    expect(r.progress['local-legend:liege']).toEqual({ current: 1, target: 12 });
    expect((await badgeRows('u1')).filter((b) => b.badgeId === 'first-sip')).toHaveLength(1);
    expect(r.newly).toEqual([]);
  });

  it('Local Legend 12/12 v1, conservé quand un 13e café arrive en v2 (Review Focus 2)', async () => {
    for (let i = 1; i <= 12; i++) await addVisit(db, 'u1', { cafeId: `k${i}`, visitedOn: day(i) });
    expect((await evaluateBadges(db, 'u1')).awarded).toContain('local-legend:liege');

    await db.insert(s.cafes).values({ id: 'k13', cityId: 'lg', slug: 'cafe-13', name: 'Café 13', address: 'Rue 13', ...LIEGE, status: 'published', createdAt: NOW, updatedAt: NOW });
    for (let i = 1; i <= 13; i++) await db.insert(s.collectionItems).values({ collectionId: 'ref-lg', version: 2, cafeId: `k${i}` });
    await db.update(s.collections).set({ version: 2 }).where(eq(s.collections.id, 'ref-lg'));

    const r = await evaluateBadges(db, 'u1');
    expect(r.awarded).toContain('local-legend:liege');
    expect(r.progress['local-legend:liege']).toEqual({ current: 12, target: 13 });
    expect(await db.select().from(s.userBadges).where(and(eq(s.userBadges.userId, 'u1'), eq(s.userBadges.badgeId, 'local-legend:liege')))).toHaveLength(1);
  });

  it('les visites déclarées comptent autant que les confirmées', async () => {
    const at = { lat: LIEGE.lat + 0.001, lon: LIEGE.lon, accuracy: 5 };
    await addVisit(db, 'u4', { cafeId: 'k1', visitedOn: day(1), position: at });
    await addVisit(db, 'u5', { cafeId: 'k1', visitedOn: day(1) });
    expect((await listVisits(db, 'u4'))[0].confirmation).toBe('confirmed');
    const [a, b] = [await evaluateBadges(db, 'u4'), await evaluateBadges(db, 'u5')];
    expect(a.progress).toEqual(b.progress);
    expect(a.awarded).toEqual(b.awarded);
  });

  it('anti-répétition : 10 visites d’un café en un mois, des notes et des photos ne font rien progresser', async () => {
    await addVisit(db, 'u6', { cafeId: 'k1', visitedOn: day(1) });
    for (let d = 1; d <= 10; d++) {
      await addVisit(db, 'u7', { cafeId: 'k1', visitedOn: day(d), notePrivate: `note ${d}`, photoR2Key: `visits/u2/p${d}` });
    }
    const [a, b] = [await evaluateBadges(db, 'u6'), await evaluateBadges(db, 'u7')];
    expect(await listVisits(db, 'u7')).toHaveLength(10);
    expect(b.progress).toEqual(a.progress);
    expect(b.awarded.sort()).toEqual(a.awarded.sort());
  });

  it('Coffee Traveller : 5 villes distinctes ; Hidden Gems : 5 cafés de la collection éditoriale', async () => {
    for (let c = 1; c <= 4; c++) {
      await db.insert(s.cities).values({ id: `c${c}`, countryId: 'be', slug: `ville-${c}`, nameFr: `Ville ${c}`, lat: 0, lon: 0, status: 'published', updatedAt: NOW });
      await db.insert(s.cafes).values({ id: `x${c}`, cityId: `c${c}`, slug: 'x', name: 'X', address: 'A', lat: 0, lon: 0, status: 'published', createdAt: NOW, updatedAt: NOW });
      await addVisit(db, 'u3', { cafeId: `x${c}`, visitedOn: day(c) });
    }
    expect((await evaluateBadges(db, 'u3')).awarded).not.toContain('coffee-traveller');
    await addVisit(db, 'u3', { cafeId: 'k1', visitedOn: day(9) });

    await db.insert(s.collections).values({ id: 'hg', slug: 'hidden-gems', kind: 'editorial', version: 1, titleFr: 'Pépites' });
    for (let i = 2; i <= 6; i++) {
      await db.insert(s.collectionItems).values({ collectionId: 'hg', version: 1, cafeId: `k${i}` });
      await addVisit(db, 'u3', { cafeId: `k${i}`, visitedOn: day(10 + i) });
    }
    const r = await evaluateBadges(db, 'u3');
    expect(r.awarded).toEqual(expect.arrayContaining(['first-sip', 'coffee-traveller', 'hidden-gems']));
    expect(r.awarded).not.toContain('espresso-explorer');
    expect(r.progress['espresso-explorer']).toEqual({ current: 10, target: 50 });
  });
});
