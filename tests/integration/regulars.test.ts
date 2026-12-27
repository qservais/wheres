import { eq } from 'drizzle-orm';
import { beforeEach, describe, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { addVisit } from '../../src/domain/collection';
import { awardCrown, cafeRegulars, crownsOf } from '../../src/domain/leaderboard';
import { balance, WOFFEE_RULES } from '../../src/domain/woffees';
import { LIEGE, seedUser, seedWorld } from '../helpers/fixtures';

const here = { lat: LIEGE.lat + 0.001, lon: LIEGE.lon, accuracy: 10 }; // sur place au café k1
const day = (n: number) => `2026-11-${String(n).padStart(2, '0')}`;
const visit = (u: string, d: number, confirmed = true) => addVisit(db, u, { cafeId: 'k1', visitedOn: day(d), position: confirmed ? here : null });
const pub = (id: string) => db.update(s.user).set({ handle: id, profilePublic: true }).where(eq(s.user.id, id));

let db: Db;
beforeEach(async () => {
  db = await seedWorld(3);
  await db.batch([db.delete(s.user)]);
  for (const id of ['ana', 'bob', 'cleo', 'dan']) { await seedUser(db, id); await pub(id); }
});

describe('les habitués d’un café', () => {
  it('rang par jours distincts confirmés ; égalité : le premier arrivé à ce nombre passe devant', async () => {
    await visit('bob', 1); await visit('bob', 5);
    await visit('ana', 2); await visit('ana', 3); // 2 jours atteints le 3, avant bob (le 5)
    await visit('cleo', 4);
    const r = await cafeRegulars(db, 'k1');
    expect(r.rows).toEqual([{ rank: 1, handle: 'ana', days: 2, public: true }, { rank: 2, handle: 'bob', days: 2, public: true }, { rank: 3, handle: 'cleo', days: 1, public: true }]);
    expect(r.crown?.handle).toBe('ana');
  });

  it('visites déclarées exclues, profils privés non participants exclus mais « Toi » classé', async () => {
    await visit('ana', 1, false); await visit('ana', 2, false); await visit('ana', 3, false);
    await visit('bob', 1);
    await visit('dan', 1); await visit('dan', 2);
    await db.update(s.user).set({ profilePublic: false }).where(eq(s.user.id, 'dan'));
    const r = await cafeRegulars(db, 'k1', { userId: 'dan' });
    expect(r.rows.map((x) => x.handle)).toEqual(['bob']);
    expect(r.me).toEqual({ rank: 1, days: 2, listed: false, toCrown: 0, lostCrown: false });
    expect(r.crown?.handle).toBe('bob'); // un profil privé ne prend pas la couronne
    expect((await cafeRegulars(db, 'k1', { userId: 'ana' })).me).toEqual({ rank: null, days: 0, listed: false, toCrown: 0, lostCrown: false });
  });

  it('profil privé qui participe au classement : listé et couronné, sans lien vers son profil', async () => {
    await visit('bob', 1);
    await visit('dan', 1); await visit('dan', 2);
    await db.update(s.user).set({ profilePublic: false, rankingOptIn: true }).where(eq(s.user.id, 'dan'));
    const r = await cafeRegulars(db, 'k1', { userId: 'dan' });
    expect(r.rows).toEqual([{ rank: 1, handle: 'dan', days: 2, public: false }, { rank: 2, handle: 'bob', days: 1, public: true }]);
    expect(r.crown).toMatchObject({ handle: 'dan', public: false });
    expect(r.me).toEqual({ rank: 1, days: 2, listed: true, toCrown: 0, lostCrown: false });
  });

  it('couronne : +20 une seule fois par café, jamais reprise', async () => {
    await visit('ana', 1);
    const before = await balance(db, 'ana');
    expect(await awardCrown(db, 'k1')).toEqual({ userId: 'ana', woffees: WOFFEE_RULES.crown });
    expect((await awardCrown(db, 'k1'))?.woffees).toBe(0);
    await visit('bob', 2); await visit('bob', 3);
    expect(await awardCrown(db, 'k1')).toEqual({ userId: 'bob', woffees: WOFFEE_RULES.crown });
    expect(await balance(db, 'ana')).toBe(before + WOFFEE_RULES.crown);
    const [held] = await crownsOf(db, 'bob');
    expect(held).toMatchObject({ id: 'k1', address: expect.any(String), cityName: expect.any(String) }); // la ligne du profil affiche l'adresse et la ville
    expect(await crownsOf(db, 'ana')).toEqual([]);
  });

  it('écart avec la Couronne : une visite de plus que le détenteur, même à égalité ; couronne perdue signalée à qui l’a portée', async () => {
    const me = async (id: string) => (await cafeRegulars(db, 'k1', { userId: id })).me;
    await visit('ana', 1); await awardCrown(db, 'k1');
    await visit('bob', 2);
    expect(await me('ana')).toMatchObject({ rank: 1, toCrown: 0, lostCrown: false }); // détentrice : rien à rattraper
    expect(await me('bob')).toMatchObject({ rank: 2, toCrown: 1, lostCrown: false }); // égalité : le premier arrivé garde sa place
    await visit('bob', 3); await awardCrown(db, 'k1');
    expect(await me('ana')).toMatchObject({ rank: 2, days: 1, toCrown: 2, lostCrown: true });
    expect(await me('bob')).toMatchObject({ toCrown: 0, lostCrown: false });
    await visit('cleo', 4);
    expect(await me('cleo')).toMatchObject({ toCrown: 2, lostCrown: false }); // ne l'a jamais portée
    // Hors liste (profil privé, hors classement) : pas d'écart annoncé, il faudrait d'abord apparaître.
    await db.update(s.user).set({ profilePublic: false }).where(eq(s.user.id, 'ana'));
    expect(await me('ana')).toMatchObject({ listed: false, toCrown: 0, lostCrown: false });
  });
});
