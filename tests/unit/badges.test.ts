import { and, eq } from 'drizzle-orm';
import { beforeEach, describe, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { cityTiers, evaluateBadges } from '../../src/domain/badges';
import { addVisit, listVisits } from '../../src/domain/collection';
import { LIEGE, NOW, seedUser, seedWorld } from '../helpers/fixtures';

let db: Db;
beforeEach(async () => {
  db = await seedWorld(12);
  for (const u of ['u1', 'u2', 'u3', 'u4', 'u5', 'u6', 'u7', 'u8']) await seedUser(db, u);
});

const badgeRows = (userId: string) => db.select().from(s.userBadges).where(eq(s.userBadges.userId, userId));
const day = (n: number) => `2026-11-${String(n).padStart(2, '0')}`;
/** Position sur place au café k<i> (fixtures : k<i> à LIEGE.lat + i × 0,001). */
const at = (i: number) => ({ lat: LIEGE.lat + i * 0.001, lon: LIEGE.lon, accuracy: 5 });

describe('badges v1', () => {
  it('3 visites du même café : 1 café, 3 visites, un seul First Sip (Review Focus 1)', async () => {
    for (const d of [1, 2, 3]) {
      await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: day(d) });
      await evaluateBadges(db, 'u1');
    }
    const r = await evaluateBadges(db, 'u1');
    expect(await listVisits(db, 'u1')).toHaveLength(3);
    expect(r.progress['espresso-explorer'].current).toBe(1);
    expect(r.progress['bronze:liege']).toEqual({ current: 1, target: 5 });
    expect((await badgeRows('u1')).filter((b) => b.badgeId === 'first-sip')).toHaveLength(1);
    expect(r.newly).toEqual([]);
  });

  it('Local Legend 12/12 v1, conservé quand un 13e café arrive en v2 (Review Focus 2)', async () => {
    for (let i = 1; i <= 12; i++) await addVisit(db, 'u1', { cafeId: `k${i}`, visitedOn: day(i), position: at(i) });
    expect((await evaluateBadges(db, 'u1')).awarded).toContain('local-legend:liege');

    await db.insert(s.cafes).values({ id: 'k13', cityId: 'lg', slug: 'cafe-13', name: 'Café 13', address: 'Rue 13', ...LIEGE, status: 'published', createdAt: NOW, updatedAt: NOW });
    for (let i = 1; i <= 13; i++) await db.insert(s.collectionItems).values({ collectionId: 'ref-lg', version: 2, cafeId: `k${i}` });
    await db.update(s.collections).set({ version: 2 }).where(eq(s.collections.id, 'ref-lg'));

    const r = await evaluateBadges(db, 'u1');
    expect(r.awarded).toContain('local-legend:liege');
    expect(r.progress['local-legend:liege']).toEqual({ current: 12, target: 13 });
    expect(await db.select().from(s.userBadges).where(and(eq(s.userBadges.userId, 'u1'), eq(s.userBadges.badgeId, 'local-legend:liege')))).toHaveLength(1);
  });

  it('les visites déclarées comptent autant que les confirmées, sauf pour Local Legend (v2) et les habitudes confirmées (v3)', async () => {
    await addVisit(db, 'u4', { cafeId: 'k1', visitedOn: day(1), position: at(1) });
    await addVisit(db, 'u5', { cafeId: 'k1', visitedOn: day(1) });
    expect((await listVisits(db, 'u4'))[0].confirmation).toBe('confirmed');
    const [a, b] = [await evaluateBadges(db, 'u4'), await evaluateBadges(db, 'u5')];
    const onSite = ['local-legend:liege', 'premier-tampon', 'jy-retourne', 'cafe-prefere', 'weekend-cafe']; // visites confirmées exigées
    const rest = (p: Record<string, unknown>) => Object.fromEntries(Object.entries(p).filter(([id]) => !onSite.includes(id)));
    expect(rest(a.progress)).toEqual(rest(b.progress));
    expect([a.progress['local-legend:liege'].current, b.progress['local-legend:liege'].current]).toEqual([1, 0]);
    expect(b.progress['premier-tampon'].current).toBe(0);
    expect(a.awarded.filter((id) => !onSite.includes(id))).toEqual(b.awarded);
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

  it('paliers de ville : cibles croissantes, Local Legend = toute la sélection', () => {
    expect(cityTiers(32).map((t) => [t.kind, t.target])).toEqual([['bronze', 5], ['argent', 10], ['or', 16], ['local-legend', 32]]);
    expect(cityTiers(12).map((t) => t.kind)).toEqual(['bronze', 'argent', 'local-legend']); // la moitié (6) ne dépasse pas l'argent
    expect(cityTiers(4).map((t) => t.kind)).toEqual(['or', 'local-legend']);
    expect(cityTiers(1).map((t) => t.kind)).toEqual(['local-legend']);
  });

  it('bronze et argent avec des visites déclarées ; Local Legend seulement avec toute la sélection confirmée', async () => {
    for (let i = 1; i <= 12; i++) await addVisit(db, 'u8', { cafeId: `k${i}`, visitedOn: day(i) });
    const r = await evaluateBadges(db, 'u8');
    expect(r.awarded).toEqual(expect.arrayContaining(['bronze:liege', 'argent:liege']));
    expect(r.awarded).not.toContain('local-legend:liege');
    expect(r.progress['local-legend:liege'].current).toBe(0);
    // La liste de référence peut avoir gagné un café dans un test précédent : on confirme tous les cafés publiés.
    for (const c of await db.select().from(s.cafes).where(eq(s.cafes.cityId, 'lg'))) await addVisit(db, 'u8', { cafeId: c.id, visitedOn: day(25), position: { lat: c.lat, lon: c.lon, accuracy: 5 } });
    const r2 = await evaluateBadges(db, 'u8');
    expect(r2.newly.sort()).toEqual(['local-legend:liege', 'premier-tampon']); // premières visites confirmées (v3)
    expect(r2.woffees).toBe(100);
  });

  it('timbres de quartier et thématiques : tous les cafés du groupe, à partir de 2 cafés', async () => {
    for (const [id, quartier, tags] of [['k1', 'Outremeuse', ['brunch']], ['k2', 'Outremeuse', ['brunch', 'matcha']], ['k3', 'Saint-Paul / Cathédrale', ['matcha']], ['k4', 'Guillemins', []]] as const) {
      await db.update(s.cafes).set({ quartier, tags: [...tags] }).where(eq(s.cafes.id, id));
    }
    await addVisit(db, 'u2', { cafeId: 'k1', visitedOn: day(1) });
    let r = await evaluateBadges(db, 'u2');
    expect(r.progress['quartier:liege:outremeuse']).toEqual({ current: 1, target: 2 });
    expect(r.info['quartier:liege:outremeuse']).toMatchObject({ name: 'Outremeuse', family: 'quartier', city: 'Liège' });
    expect(r.progress['theme:liege:matcha']).toEqual({ current: 0, target: 2 });
    expect(r.progress['quartier:liege:guillemins']).toBeUndefined(); // un seul café : pas de timbre
    expect(r.progress['theme:liege:torrefaction']).toBeUndefined();
    await addVisit(db, 'u2', { cafeId: 'k2', visitedOn: day(2) });
    r = await evaluateBadges(db, 'u2');
    expect(r.newly).toEqual(expect.arrayContaining(['quartier:liege:outremeuse', 'theme:liege:brunch']));
    expect(r.awarded).not.toContain('theme:liege:matcha');
  });
});
