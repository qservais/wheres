import { beforeEach, describe, expect, it } from 'vitest';
import { eq } from 'drizzle-orm';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { addPastVisits, addVisit, InvalidVisitError, NotFoundError, setVisitDate } from '../../src/domain/collection';
import { cafeTallies, likeCounts, toggleLike } from '../../src/domain/likes';
import { balance } from '../../src/domain/woffees';
import { POST as postDate } from '../../src/pages/api/visits/[id]/date';
import { apiCtx, LIEGE, NOW, seedUser, seedWorld } from '../helpers/fixtures';

let db: Db;
let u1: Awaited<ReturnType<typeof seedUser>>;
beforeEach(async () => {
  db = await seedWorld(3);
  for (const t of [s.visits, s.woffeeLedger, s.userBadges, s.user]) await db.delete(t);
  u1 = await seedUser(db, 'u1');
  await seedUser(db, 'u2');
});
const row = (id: string) => db.select().from(s.visits).where(eq(s.visits.id, id)).get();

describe('corriger la date d’un passage', () => {
  it('passage noté : la date change, il reste noté, pas un woffee de plus', async () => {
    const v = await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-20' });
    const before = await balance(db, 'u1');
    await setVisitDate(db, 'u1', v.id, '2026-12-18', NOW);
    expect(await row(v.id)).toMatchObject({ visitedOn: '2026-12-18', retro: null, confirmation: 'declared' });
    expect(await balance(db, 'u1')).toBe(before);
  });

  it('souvenir sans date : daté au jour, il reste un souvenir', async () => {
    const { added: [v] } = await addPastVisits(db, 'u1', [{ cafeId: 'k1' }], NOW);
    await setVisitDate(db, 'u1', v.id, '2024-05-04', NOW);
    expect(await row(v.id)).toMatchObject({ visitedOn: '2024-05-04', retro: 'day' });
  });

  it('refuse le futur, une date mal formée, un jour déjà pris, un passage confirmé et le passage d’un autre', async () => {
    const v = await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-10' });
    await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-11' });
    for (const day of ['2027-01-01', '2026-12', '', '2024-02-30', '2026-12-11']) await expect(setVisitDate(db, 'u1', v.id, day, NOW), day).rejects.toBeInstanceOf(InvalidVisitError);
    const c = await addVisit(db, 'u1', { cafeId: 'k2', visitedOn: '2026-12-10', position: { lat: LIEGE.lat + 0.002, lon: LIEGE.lon, accuracy: 10 } });
    expect(c.confirmation).toBe('confirmed');
    await expect(setVisitDate(db, 'u1', c.id, '2026-12-09', NOW)).rejects.toBeInstanceOf(InvalidVisitError);
    await expect(setVisitDate(db, 'u2', v.id, '2026-12-09', NOW)).rejects.toBeInstanceOf(NotFoundError);
    expect((await row(v.id))!.visitedOn).toBe('2026-12-10');
  });

  it('route : retour au passage, ou au même endroit avec erreur=date', async () => {
    const v = await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2024-12-10' });
    const post = async (visitedOn: string) => {
      const fd = new FormData(); fd.set('visitedOn', visitedOn); fd.set('next', '/fr/passport/journal/?annee=2024#v-1');
      return (await postDate(apiCtx(new Request('https://wheres.coffee/api/visits/x/date/', { method: 'POST', body: fd }), u1, { id: v.id }))).headers.get('location');
    };
    expect(await post('2024-12-09')).toBe('/fr/passport/journal/?annee=2024#v-1');
    expect(await post('2999-01-01')).toBe('/fr/passport/journal/?annee=2024&erreur=date#v-1');
    expect((await row(v.id))!.visitedOn).toBe('2024-12-09');
  });
});

it('tri d’Explorer : un membre compte une fois par café, même après plusieurs passages', async () => {
  for (const [u, cafeId, visitedOn] of [['u1', 'k1', '2026-12-01'], ['u1', 'k1', '2026-12-02'], ['u1', 'k2', '2026-12-02'], ['u2', 'k2', '2026-12-02']]) await addVisit(db, u, { cafeId, visitedOn });
  expect([...(await cafeTallies(db)).visites].sort()).toEqual([['k1', 1], ['k2', 2]]);
});

it('tri d’Explorer : les « j’aime » sans compte s’affichent mais ne classent pas', async () => {
  await db.delete(s.cafeLikes);
  for (const voter of ['a:1', 'a:2', 'a:3', 'u:u1']) await toggleLike(db, voter === 'u:u1' ? 'k2' : 'k1', voter);
  expect([...(await cafeTallies(db)).likes]).toEqual([['k2', 1]]);
  expect((await likeCounts(db, ['k1'], null)).counts).toEqual({ k1: 3 });
});
