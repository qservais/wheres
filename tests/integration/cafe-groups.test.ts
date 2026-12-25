import { beforeEach, describe, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { evaluateBadges } from '../../src/domain/badges';
import { appliquer } from '../../scripts/ops/ops';
import { seedUser, seedWorld } from '../helpers/fixtures';

let db: Db;
beforeEach(async () => {
  db = await seedWorld(4);
  await db.batch([db.delete(s.cafeGroupMembers), db.delete(s.cafeGroups), db.delete(s.visits), db.delete(s.userBadges), db.delete(s.user)]);
  await seedUser(db, 'u1');
});

describe('chaque adresse reste un café distinct', () => {
  it('deux adresses d’une enseigne visitées = 2 cafés pour les badges ; lecture seule n’attribue rien', async () => {
    for (const cafe of ['k1', 'k2']) await appliquer(db, 'cafe enseigne', { cafe, enseigne: 'balio', nom: 'Baliô Café' });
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
