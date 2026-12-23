import { beforeAll, describe, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { loadYear } from '../../src/domain/year';
import { seedUser, seedWorld } from '../helpers/fixtures';

// « Ton année en cafés » lue en base : année civile de Bruxelles, visites du membre seul, secrets comptés sans être nommés.
let db: Db;
const at = (iso: string) => new Date(iso);
beforeAll(async () => {
  db = await seedWorld(3);
  await seedUser(db, 'u1');
  await seedUser(db, 'u2');
  await db.insert(s.visits).values([
    { id: 'a', userId: 'u1', cafeId: 'k1', visitedOn: '2026-12-31', confirmation: 'confirmed', drink: 'latte', createdAt: at('2026-12-31T10:00:00Z'), confirmedAt: at('2026-12-31T10:00:00Z') },
    { id: 'b', userId: 'u1', cafeId: 'k2', visitedOn: '2027-01-01', confirmation: 'confirmed', createdAt: at('2026-12-31T23:10:00Z'), confirmedAt: at('2026-12-31T23:10:00Z') },
    { id: 'c', userId: 'u2', cafeId: 'k3', visitedOn: '2026-12-30', confirmation: 'confirmed', createdAt: at('2026-12-30T10:00:00Z'), confirmedAt: at('2026-12-30T10:00:00Z') },
  ]);
  await db.insert(s.userBadges).values({ userId: 'u1', badgeId: 'first-sip', ruleVersion: 1, awardedAt: at('2026-12-31T10:00:00Z') });
  await db.insert(s.secretStickers).values({ userId: 'u1', stickerId: 'nom-tres-secret', awardedAt: at('2026-12-31T10:00:00Z') });
});

describe('ton année en cafés (base)', () => {
  it('le 31 décembre à Bruxelles : l’année qui s’achève, avec ses seules visites', async () => {
    const y = await loadYear(db, 'u1', at('2026-12-31T22:59:00Z'));
    expect(y).toMatchObject({ year: 2026, visits: 1, cafes: 1, stamps: 1, stickers: ['first-sip'], secrets: 1, first: { cafe: 'Café 1', on: '2026-12-31' } });
  });

  it('une minute après minuit à Bruxelles (23 h 01 UTC) : la nouvelle année, qui repart de ses propres chiffres', async () => {
    const y = await loadYear(db, 'u1', at('2026-12-31T23:01:00Z'));
    expect(y).toMatchObject({ year: 2027, visits: 1, cafes: 1, stickers: [], secrets: 0, first: { cafe: 'Café 2', on: '2027-01-01' } });
  });

  it('un sticker secret n’est jamais nommé : seul leur nombre sort', async () => {
    const y = await loadYear(db, 'u1', at('2026-12-31T12:00:00Z'));
    expect(y.secrets).toBe(1);
    expect(JSON.stringify(y)).not.toContain('nom-tres-secret');
  });

  it('un membre sans visite cette année : état vide, jamais les chiffres d’un autre', async () => {
    expect(await loadYear(db, 'u2', at('2027-06-01T12:00:00Z'))).toMatchObject({ year: 2027, visits: 0, cafes: 0, stamps: 0, first: null });
    expect((await loadYear(db, 'u2', at('2026-12-31T12:00:00Z'))).first?.cafe).toBe('Café 3');
  });
});
