// Le guide dans une ville d'un autre fuseau et d'un autre pays : fiches, listes, Accueil, passages. Villes et cafés fictifs.
import { eq } from 'drizzle-orm';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { accueilMembre, accueilPublic, lireEdition, villes } from '../../src/domain/accueil';
import { getCafe, jourDuCafe, listPublishedCafes, openings } from '../../src/domain/cafes';
import { addPastVisits, addVisit, InvalidVisitError, setVisitDate } from '../../src/domain/collection';
import { creerSelection, lireSelection, publierSelection } from '../../src/domain/selections';
import { instantDe } from '../../src/lib/heure-ville';
import { GET as listCafes } from '../../src/pages/api/cafes.json';
import { GET as detailCafe } from '../../src/pages/api/cafes/[city]/[cafe].json';
import { GET as getVisits, POST as postVisit } from '../../src/pages/api/visits';
import { callApp } from '../helpers/app';
import { NOW, seedUser, seedWorld } from '../helpers/fixtures';

// 23 h 30 UTC le mardi 15/12/2026 : mercredi 0 h 30 à Bruxelles, mardi 18 h 30 à New York, mercredi 8 h 30 à Tokyo.
const SOIR = new Date('2026-12-15T23:30:00Z'), NY = 'America/New_York', TOKYO = 'Asia/Tokyo', POS = { lat: 10, lon: 10 };
let db: Db, me: Awaited<ReturnType<typeof seedUser>>;
const at = (iso: string | Date) => vi.useFakeTimers({ toFake: ['Date'], now: new Date(iso) });

beforeEach(async () => {
  db = await seedWorld(3);
  for (const t of [s.selections, s.visits, s.woffeeLedger, s.userBadges, s.user]) await db.delete(t);
  await db.insert(s.countries).values([['us', 'etats-unis'], ['jp', 'japon'], ['nl', 'pays-bas']].map(([id, slug]) => ({ id, slug, nameFr: slug, currency: 'EUR', status: 'published' as const }))).onConflictDoNothing();
  await db.insert(s.cities).values(([['ny', 'us', 'new-york', NY], ['tk', 'jp', 'tokyo', TOKYO], ['ma', 'nl', 'maastricht', 'Europe/Amsterdam']] as const)
    .map(([id, countryId, slug, timezone]) => ({ id, countryId, slug, nameFr: slug, ...POS, timezone, status: 'published' as const, updatedAt: NOW }))).onConflictDoNothing();
  for (const [city, p] of [['ny', 'n'], ['tk', 't'], ['ma', 'm']]) for (const i of [1, 2, 3, 4, 5]) {
    const id = `${p}${i}`;
    await db.insert(s.cafes).values({ id, cityId: city, slug: id, name: `Café ${id}`, address: 'Rue', ...POS, status: 'published', quartier: 'Centre', tags: ['patisserie'], createdAt: NOW, updatedAt: NOW }).onConflictDoNothing();
    await db.insert(s.cafeMedia).values({ id: `m-${id}`, cafeId: id, r2Key: `cafes/${id}/1.webp`, sourceUrl: 'https://x.test', author: 'X', platform: 'site officiel', retrievedAt: NOW, position: 1 }).onConflictDoNothing();
    await db.insert(s.openingHours).values([0, 1, 2, 3, 4, 5, 6].map((weekday) => ({ cafeId: id, weekday, opens: '08:00', closes: '18:00', source: 'x', verifiedAt: NOW }))).onConflictDoNothing();
  }
  me = await seedUser(db, 'u1');
});
afterEach(() => { vi.useRealTimers(); });

const ville = async (slug: string) => (await villes(db)).find((v) => v.slug === slug)!;
const edition = async (slug: string, now: Date) => lireEdition(db, await ville(slug), now);
const tampon = async (cafeId: string, form: Record<string, string> = {}) => callApp(postVisit, { user: me, form: { cafeId, lat: '10', lon: '10', accuracy: '10', ...form } });

describe('fiches et listes', () => {
  it('statut et attributs « ouvert », « maintenant », « demain » : à l’heure de chaque ville, dans une même liste', async () => {
    const all = await listPublishedCafes(db), o = await openings(db, SOIR), c = (id: string) => all.find((x) => x.id === id)!;
    expect([o.status(c('n1')).text, o.status(c('t1')).text]).toEqual(['Fermé · Rouvre demain à 8\u202Fh', 'Ouvert jusqu’à 18\u202Fh']);
    expect([o.tags(c('n1')), o.tags(c('t1'))]).toEqual([['patisserie', 'ouvert', 'demain'], ['patisserie', 'ouvert', 'maintenant', 'demain']]);
    expect(o.times(c('n1'))).toMatchObject({ tz: NY, pays: 'etats-unis' });
    expect(Object.keys(o.times(c('k1'))!).sort()).toEqual(['h', 'x']); // Liège : la charge utile n'a pas bougé
  });
  it('jour particulier : la fiche le garde tant que la journée n’est pas finie dans la ville', async () => {
    await db.insert(s.openingExceptions).values(['n1', 't1'].map((cafeId) => ({ id: `x-${cafeId}`, cafeId, date: '2026-12-15', closed: true, source: 'https://x.test', status: 'approved' as const }))).onConflictDoNothing();
    at(SOIR);
    expect((await getCafe(db, 'new-york', 'n1'))!.exceptions.map((e) => e.date)).toEqual(['2026-12-15']);
    expect((await getCafe(db, 'tokyo', 't1'))!.exceptions).toEqual([]);
    vi.useRealTimers();
    await db.delete(s.openingExceptions);
  });
  it('API : `timezone` sur chaque café, dans la liste et dans la fiche ; férié incertain selon le pays', async () => {
    at('2027-04-20T10:00:00Z');
    const { body } = await callApp(listCafes), c = (id: string) => body.cafes.find((x: any) => x.id === id);
    expect([c('k1').timezone, c('n1').timezone, c('t1').timezone, c('m1').timezone]).toEqual(['Europe/Brussels', NY, TOKYO, 'Europe/Amsterdam']);
    expect(c('m1').exceptions.map((e: any) => e.date)).toEqual(['2027-04-27', '2027-05-05', '2027-05-06', '2027-05-17']);
    expect(c('n1').exceptions).toEqual([]);
    const d = (await callApp(detailCafe, { params: { city: 'tokyo', cafe: 't1' } })).body;
    expect([d.timezone, d.cafe.timezone, d.cafe.open.state]).toEqual([TOKYO, TOKYO, 'closed']); // 19 h à Tokyo
  });
});

describe('Accueil', () => {
  it('le jour, le numéro et la une changent à minuit dans la ville', async () => {
    const e = async (slug: string, iso: string) => { const x = await edition(slug, new Date(iso)); return [x.day, x.numero, accueilPublic(x).une[0].cafe.id] as const; };
    const [soir, minuitBxl, minuitNy] = [await e('new-york', '2026-12-15T22:30:00Z'), await e('new-york', '2026-12-15T23:30:00Z'), await e('new-york', '2026-12-16T05:30:00Z')];
    expect(minuitBxl).toEqual(soir);
    expect([soir[0], minuitNy[0]]).toEqual(['2026-12-15', '2026-12-16']);
    expect(minuitNy[2]).not.toBe(soir[2]);
    expect((await e('tokyo', '2026-12-15T15:30:00Z'))[0]).toBe('2026-12-16');
    // Le numéro, lui, change le lundi : le 21/12/2026 à 0 h 30 heure de New York, pas à 0 h 30 heure de Bruxelles.
    const [dimanche, lundi] = [await e('new-york', '2026-12-20T23:30:00Z'), await e('new-york', '2026-12-21T05:30:00Z')];
    expect(lundi[1]).toBe(dimanche[1] + 1);
    expect((await edition('liege', SOIR)).day).toBe('2026-12-16');
  });
  it('sélection programmée : « 16 décembre, 8 h » à l’heure de la ville devient un instant, le même pour tous', async () => {
    for (const [city, slug, tz, utc] of [['ny', 'new-york', NY, '2026-12-16T13:00:00Z'], ['tk', 'tokyo', TOKYO, '2026-12-15T23:00:00Z']] as const) {
      const from = instantDe('2026-12-16T08:00', tz), now = new Date('2026-12-15T09:00:00Z');
      if (from.kind !== 'ok') throw new Error(from.kind);
      expect(from.at).toEqual(new Date(utc));
      const id = await creerSelection(db, 'chef', city, { theme: 'patisseries', title: 'Huit heures', intro: null, pinned: [], excluded: [], featured: false }, now);
      await publierSelection(db, 'chef', (await lireSelection(db, id))!.row, { startsAt: from.at, endsAt: null }, tz, now);
      const titre = async (d: number) => accueilPublic(await edition(slug, new Date(+from.at + d))).selection?.title;
      expect(await titre(-1)).not.toBe('Huit heures');
      expect(await titre(0)).toBe('Huit heures');
    }
  });
  it('« Comme d’hab ? » : trois mardis soir à New York, retrouvés un mardi soir là-bas', async () => {
    await db.update(s.openingHours).set({ closes: '22:00' }).where(eq(s.openingHours.cafeId, 'n1'));
    for (const d of ['2026-11-24', '2026-12-01', '2026-12-08']) await db.insert(s.visits).values({ id: `v-${d}`, userId: 'u1', cafeId: 'n1', visitedOn: d, confirmation: 'confirmed', confirmedAt: new Date(`${d}T23:30:00Z`), createdAt: new Date(`${d}T23:30:00Z`) });
    const m = await accueilMembre(db, me, await edition('new-york', SOIR), { dhab: true, pres: true });
    expect(m).toMatchObject({ une: 'dhab', envies: { dhab: { cafeId: 'n1' }, phrase: 'Ton café du mardi soir.' } });
    expect((await accueilMembre(db, me, await edition('tokyo', SOIR), { dhab: true, pres: true })).envies).toBeNull();
    await db.update(s.openingHours).set({ closes: '18:00' }).where(eq(s.openingHours.cafeId, 'n1'));
  });
});

describe('un passage porte la date de la ville du café', () => {
  it('jour du café ; un café inconnu prend Bruxelles', async () => {
    expect(await Promise.all(['k1', 'n1', 't1', 'rien'].map((id) => jourDuCafe(db, id, SOIR)))).toEqual(['2026-12-16', '2026-12-15', '2026-12-16', '2026-12-16']);
  });
  it('tampon à New York le soir et à Tokyo le matin : confirmés, à la date de là-bas', async () => {
    at(SOIR);
    expect((await tampon('n1')).body).toMatchObject({ confirmed: true, visit: { visitedOn: '2026-12-15' } });
    vi.setSystemTime(new Date('2026-12-15T22:30:00Z')); // encore mardi à Bruxelles, mercredi 7 h 30 à Tokyo
    expect((await tampon('t1', { visitedOn: '2026-12-16' })).body).toMatchObject({ confirmed: true, visit: { visitedOn: '2026-12-16' } });
    expect((await callApp(getVisits, { user: me, query: '?cafeId=t1' })).body).toMatchObject({ today: { confirmation: 'confirmed' }, visits: 1 });
  });
  it('« déjà passé » dure la journée de la ville : minuit à Bruxelles ne donne pas un second tampon', async () => {
    at('2026-12-15T22:30:00Z');
    const un = (await tampon('n1')).body;
    vi.setSystemTime(SOIR);
    const deux = (await tampon('n1')).body;
    expect(deux.visit.id).toBe(un.visit.id);
    expect(await db.select().from(s.visits)).toHaveLength(1);
    vi.setSystemTime(new Date('2026-12-16T05:30:00Z')); // 0 h 30 à New York
    expect((await callApp(getVisits, { user: me, query: '?cafeId=n1' })).body.today).toBeNull();
    expect((await tampon('n1')).body.visit.visitedOn).toBe('2026-12-16');
  });
  it('demain, dans la ville : refusé, même si Bruxelles y est déjà', async () => {
    at(SOIR);
    expect((await tampon('n1', { visitedOn: '2026-12-16' })).status).toBe(422);
    expect(await db.select().from(s.visits)).toHaveLength(0);
  });
  it('Liège : rien ne change', async () => {
    at(SOIR);
    expect((await callApp(postVisit, { user: me, form: { cafeId: 'k1' } })).body).toMatchObject({ visit: { visitedOn: '2026-12-16' } });
    expect((await callApp(postVisit, { user: me, form: { cafeId: 'k2', visitedOn: '2026-12-17' } })).status).toBe(422);
  });
  it('souvenirs et date corrigée : le futur se juge dans la ville du café', async () => {
    await expect(addPastVisits(db, 'u1', [{ cafeId: 'n1', visitedOn: '2026-12-16' }], SOIR)).rejects.toBeInstanceOf(InvalidVisitError);
    const { added } = await addPastVisits(db, 'u1', [{ cafeId: 't1', visitedOn: '2026-12-16' }, { cafeId: 'n2' }], SOIR);
    expect(added).toHaveLength(2);
    expect((await db.select().from(s.visits)).map((v) => [v.cafeId, v.visitedOn]).sort()).toEqual([['n2', '2026-12-15'], ['t1', '2026-12-16']]);
    const v = await addVisit(db, 'u1', { cafeId: 'n3', visitedOn: '2026-12-10' });
    await expect(setVisitDate(db, 'u1', v.id, '2026-12-16', SOIR)).rejects.toBeInstanceOf(InvalidVisitError);
    await setVisitDate(db, 'u1', v.id, '2026-12-15', SOIR);
  });
});
