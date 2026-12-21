import { beforeEach, describe, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { evaluateBadges } from '../../src/domain/badges';
import { groupsOf } from '../../src/domain/cafe-groups';
import { OpsError, setCafeGroup } from '../../scripts/ops/ops';
import { seedUser, seedWorld } from '../helpers/fixtures';

let db: Db;
beforeEach(async () => {
  db = await seedWorld(4);
  await db.batch([db.delete(s.cafeGroupMembers), db.delete(s.cafeGroups), db.delete(s.visits), db.delete(s.userBadges), db.delete(s.user)]);
  await seedUser(db, 'u1');
});

describe('set-cafe-group (ops)', () => {
  it('groupe deux adresses de la même ville, rejouable, puis --clear', async () => {
    await setCafeGroup(db, ['k1', 'cafe-2'], { slug: 'balio', name: 'Baliô Café' });
    const again = await setCafeGroup(db, ['k1', 'k2'], { slug: 'balio' });
    expect(again).toMatchObject({ id: 'lg:balio', name: 'Baliô Café' });
    expect([...(await groupsOf(db)).keys()].sort()).toEqual(['k1', 'k2']);
    await setCafeGroup(db, ['k1', 'k2'], null);
    expect((await groupsOf(db)).size).toBe(0);
    expect(await db.select().from(s.cafeGroups)).toHaveLength(0);
  });

  it('refuse deux villes', async () => {
    await db.insert(s.cities).values({ id: 'nm', countryId: 'be', slug: 'namur', nameFr: 'Namur', lat: 50.46, lon: 4.87, status: 'published', updatedAt: new Date() });
    await db.insert(s.cafes).values({ id: 'n1', cityId: 'nm', slug: 'mug-namur', name: 'Mug', address: 'Rue 1', lat: 50.46, lon: 4.87, status: 'published', createdAt: new Date(), updatedAt: new Date() });
    await expect(setCafeGroup(db, ['k1', 'n1'], { slug: 'mug', name: 'Mug' })).rejects.toBeInstanceOf(OpsError);
  });
});

describe('chaque adresse reste un café distinct', () => {
  it('deux adresses d’une enseigne visitées = 2 cafés pour les badges ; lecture seule n’attribue rien', async () => {
    await setCafeGroup(db, ['k1', 'k2'], { slug: 'balio', name: 'Baliô Café' });
    for (const id of ['k1', 'k2']) {
      await db.insert(s.visits).values({ id: `v-${id}`, userId: 'u1', cafeId: id, visitedOn: '2026-12-20', confirmation: 'declared', createdAt: new Date() });
    }
    const ro = await evaluateBadges(db, 'u1', new Date(), { award: false });
    expect(ro.progress['first-sip'].current).toBe(1); // target 1
    expect(ro.progress['espresso-explorer'].current).toBe(2);
    expect(ro.newly).toEqual([]);
    expect(await db.select().from(s.userBadges)).toHaveLength(0);
    expect((await evaluateBadges(db, 'u1')).newly.length).toBeGreaterThan(0);
  });
});
