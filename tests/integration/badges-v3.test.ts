import { eq, ne } from 'drizzle-orm';
import { beforeEach, describe, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { BADGE_RULES, badgeFamily, evaluateBadges } from '../../src/domain/badges';
import { addVisit, deleteVisit } from '../../src/domain/collection';
import { loadPassport } from '../../src/domain/passport';
import { visitTicket } from '../../src/domain/ticket';
import { balance, WOFFEE_RULES } from '../../src/domain/woffees';
import { LIEGE, NOW, seedUser, seedWorld } from '../helpers/fixtures';

let db: Db;
const USERS = ['u1', 'u2'];
beforeEach(async () => {
  db = await seedWorld(12);
  // Stockage D1 partagé dans le fichier : on repart de zéro (membres en cascade, quartiers et tags des cafés).
  await db.batch([db.delete(s.user), db.update(s.cafes).set({ quartier: null, tags: [] })]);
  for (const u of USERS) await seedUser(db, u);
});

/** Sur place au café k<i>. */
const at = (i: number) => ({ lat: LIEGE.lat + i * 0.001, lon: LIEGE.lon, accuracy: 5 });
const confirmed = (u: string, i: number, day: string) => addVisit(db, u, { cafeId: `k${i}`, visitedOn: day, position: at(i) });
const declared = (u: string, i: number, day: string) => addVisit(db, u, { cafeId: `k${i}`, visitedOn: day });
const awarded = async (u: string) => (await evaluateBadges(db, u, NOW)).awarded;
const setCafe = (i: number, v: { quartier?: string | null; tags?: string[] }) => db.update(s.cafes).set(v).where(eq(s.cafes.id, `k${i}`));
const day = (n: number) => `2026-11-${String(n).padStart(2, '0')}`; // 2026-11-02 … : lundi 2, mardi 3…
const WEEKEND = ['2026-12-05', '2026-12-06', '2026-12-12', '2026-12-13', '2026-12-19']; // samedis et dimanches
const review = (u: string, i: number, status: 'published' | 'hidden' = 'published') =>
  db.insert(s.reviews).values({ id: `${u}-r${i}`, cafeId: `k${i}`, userId: u, body: 'Bon.', status, createdAt: NOW, updatedAt: NOW });

describe('badges v3', () => {
  it('version 3 ; familles Bienvenue, Habitudes, Voyage, Avis', () => {
    expect(BADGE_RULES.version).toBe(3);
    expect(['bonjour-cafe', 'premier-tampon'].map(badgeFamily)).toEqual(['bienvenue', 'bienvenue']);
    expect(['jy-retourne', 'cafe-prefere', 'weekend-cafe', 'specialite'].map(badgeFamily)).toEqual(Array(4).fill('habitudes'));
    expect(['new-city', 'three-cities', 'explorer-100', 'tour-liege', 'hors-sentiers'].map(badgeFamily)).toEqual(Array(5).fill('voyage'));
    expect(['grand-bonheur', 'one-more'].map(badgeFamily)).toEqual(['avis', 'avis']);
    expect(badgeFamily('carnet-complet:liege')).toBe('ville');
    expect(badgeFamily('theme:liege:filtre')).toBe('theme');
  });

  it('bonjour-cafe : dès le premier calcul, sans woffees ; personne n’a de collection vide', async () => {
    const r = await evaluateBadges(db, 'u1', NOW);
    expect(r.newly).toEqual(['bonjour-cafe']);
    expect(r.woffees).toBe(0);
    expect(await balance(db, 'u1')).toBe(0);
    expect((await evaluateBadges(db, 'u1', NOW)).newly).toEqual([]);
  });

  it('premier-tampon : première visite confirmée ; une visite déclarée donne First Sip mais pas le tampon', async () => {
    await declared('u1', 1, day(2));
    let a = await awarded('u1');
    expect(a).toContain('first-sip');
    expect(a).not.toContain('premier-tampon');
    await confirmed('u1', 2, day(3));
    a = await awarded('u1');
    expect(a).toContain('premier-tampon');
  });

  it('jy-retourne : 3 cafés avec 2 visites confirmées à des jours différents ; une déclarée ne compte pas', async () => {
    for (const i of [1, 2]) for (const d of [2, 3]) await confirmed('u1', i, day(d));
    await confirmed('u1', 3, day(2));
    await declared('u1', 3, day(3));
    expect(await awarded('u1')).not.toContain('jy-retourne');
    await confirmed('u1', 3, day(4));
    expect(await awarded('u1')).toContain('jy-retourne');
  });

  it('cafe-prefere : 5 visites confirmées du même café, 5 jours ; 4 confirmées + 1 déclarée ne suffisent pas', async () => {
    for (const d of [2, 3, 4, 5]) await confirmed('u1', 1, day(d));
    await declared('u1', 1, day(6));
    await confirmed('u1', 1, day(5)); // même jour : fusion, pas une 5e visite
    let r = await evaluateBadges(db, 'u1', NOW);
    expect(r.progress['cafe-prefere']).toEqual({ current: 4, target: 5 });
    expect(r.awarded).not.toContain('cafe-prefere');
    await confirmed('u1', 1, day(7));
    r = await evaluateBadges(db, 'u1', NOW);
    expect(r.awarded).toContain('cafe-prefere');
  });

  it('new-city à 2 villes, three-cities à 3 ; Coffee Traveller reste à 5', async () => {
    for (const c of [1, 2]) {
      await db.insert(s.cities).values({ id: `c${c}`, countryId: 'be', slug: `ville-${c}`, nameFr: `Ville ${c}`, lat: 0, lon: 0, status: 'published', updatedAt: NOW }).onConflictDoNothing();
      await db.insert(s.cafes).values({ id: `x${c}`, cityId: `c${c}`, slug: `x${c}`, name: 'X', address: 'A', lat: 0, lon: 0, status: 'published', createdAt: NOW, updatedAt: NOW }).onConflictDoNothing();
    }
    await declared('u1', 1, day(2));
    expect(await awarded('u1')).not.toContain('new-city');
    await addVisit(db, 'u1', { cafeId: 'x1', visitedOn: day(3) });
    let a = await awarded('u1');
    expect(a).toContain('new-city');
    expect(a).not.toContain('three-cities');
    await addVisit(db, 'u1', { cafeId: 'x2', visitedOn: day(4) });
    a = await awarded('u1');
    expect(a).toContain('three-cities');
    expect(a).not.toContain('coffee-traveller');
  });

  it('objectifs hors d’atteinte : marqués tant que le guide publie moins de villes ou de cafés que la cible, ou sans collection', async () => {
    await db.batch([db.delete(s.cafes).where(ne(s.cafes.cityId, 'lg')), db.delete(s.cities).where(ne(s.cities.id, 'lg'))]); // villes laissées par les autres tests
    await declared('u1', 1, day(2));
    const far = async () => { const { info } = await evaluateBadges(db, 'u1', NOW, { award: false }); return Object.keys(info).filter((id) => info[id].out).sort(); };
    // 12 cafés publiés dans une seule ville, pas de collection « Pépites ».
    expect(await far()).toEqual(['coffee-traveller', 'espresso-explorer', 'explorer-100', 'hidden-gems', 'new-city', 'three-cities']);
    // Une deuxième ville publiée avec un café : « Nouvelle ville » redevient possible, pas « 3 villes ».
    await db.insert(s.cities).values({ id: 'c9', countryId: 'be', slug: 'ville-9', nameFr: 'Ville 9', lat: 0, lon: 0, status: 'published', updatedAt: NOW });
    await db.insert(s.cafes).values({ id: 'x9', cityId: 'c9', slug: 'x9', name: 'X', address: 'A', lat: 0, lon: 0, status: 'published', createdAt: NOW, updatedAt: NOW });
    expect(await far()).toEqual(['coffee-traveller', 'espresso-explorer', 'explorer-100', 'hidden-gems', 'three-cities']);
    // Un café en brouillon ou une ville non publiée n'ouvrent rien.
    await db.update(s.cafes).set({ status: 'draft' }).where(eq(s.cafes.id, 'x9'));
    expect(await far()).toContain('new-city');
    await db.batch([db.delete(s.cafes).where(eq(s.cafes.id, 'x9')), db.delete(s.cities).where(eq(s.cities.id, 'c9'))]);
  });

  it('passeport : seul le tableau de bord attribue ce qui est mérité, et le remonte pour le révéler', async () => {
    expect((await loadPassport(db, 'u1')).newly).toEqual([]); // planche, Moi, document : lecture seule
    expect(await db.select().from(s.userBadges)).toHaveLength(0);
    expect((await loadPassport(db, 'u1', { award: true })).newly).toEqual(['bonjour-cafe']);
    expect((await loadPassport(db, 'u1', { award: true })).newly).toEqual([]); // révélé une seule fois
  });

  it('explorer-100 : 100 cafés différents, pas 99', async () => {
    await db.insert(s.cities).values({ id: 'big', countryId: 'be', slug: 'grande-ville', nameFr: 'Grande ville', lat: 0, lon: 0, status: 'published', updatedAt: NOW }).onConflictDoNothing();
    const ids = Array.from({ length: 100 }, (_, i) => `b${i}`);
    await db.batch(ids.map((id) => db.insert(s.cafes).values({ id, cityId: 'big', slug: id, name: id, address: 'A', lat: 0, lon: 0, status: 'published', createdAt: NOW, updatedAt: NOW }).onConflictDoNothing()) as [any, ...any[]]);
    await db.batch(ids.slice(0, 99).map((id) => db.insert(s.visits).values({ id: `v-${id}`, userId: 'u1', cafeId: id, visitedOn: day(2), createdAt: NOW })) as [any, ...any[]]);
    let r = await evaluateBadges(db, 'u1', NOW);
    expect(r.progress['explorer-100']).toEqual({ current: 99, target: 100 });
    expect(r.awarded).not.toContain('explorer-100');
    await db.insert(s.visits).values({ id: 'v-b99', userId: 'u1', cafeId: 'b99', visitedOn: day(2), createdAt: NOW });
    r = await evaluateBadges(db, 'u1', NOW);
    expect(r.awarded).toContain('explorer-100');
  });

  it('tour-liege : des cafés dans 5 quartiers de Liège, pas 4', async () => {
    const qs = ['Outremeuse', 'Guillemins', 'Sclessin', 'Belle-Île', 'Centre / Carré'];
    for (const [i, q] of qs.entries()) await setCafe(i + 1, { quartier: q });
    await setCafe(6, { quartier: 'Outremeuse' });
    for (const i of [1, 2, 3, 4, 6]) await declared('u1', i, day(2)); // 4 quartiers (k6 répète Outremeuse)
    expect(await awarded('u1')).not.toContain('tour-liege');
    await declared('u1', 5, day(2));
    expect(await awarded('u1')).toContain('tour-liege');
  });

  it('hors-sentiers : 5 cafés de Liège hors du Centre et du Carré, qui ne comptent pas', async () => {
    for (const i of [1, 2, 3, 4]) await setCafe(i, { quartier: 'Outremeuse' });
    await setCafe(5, { quartier: 'Centre' });
    await setCafe(7, { quartier: 'Le Carré' });
    await setCafe(6, { quartier: 'Guillemins' });
    for (const i of [1, 2, 3, 4, 5, 7]) await declared('u1', i, day(2));
    expect(await awarded('u1')).not.toContain('hors-sentiers');
    await declared('u1', 6, day(2));
    expect(await awarded('u1')).toContain('hors-sentiers');
  });

  it('weekend-cafe : 5 cafés confirmés un samedi ou un dimanche ; une déclarée ou un vendredi ne comptent pas', async () => {
    for (const i of [1, 2, 3, 4]) await confirmed('u1', i, WEEKEND[i - 1]);
    await declared('u1', 5, WEEKEND[4]);
    await confirmed('u1', 6, '2026-12-18'); // vendredi
    let r = await evaluateBadges(db, 'u1', NOW);
    expect(r.progress['weekend-cafe']).toEqual({ current: 4, target: 5 });
    await confirmed('u1', 7, '2026-12-20'); // dimanche
    r = await evaluateBadges(db, 'u1', NOW);
    expect(r.awarded).toContain('weekend-cafe');
  });

  it('thème Filtre (theme:liege:filtre) : tous les cafés « filtre » de la sélection, à partir de 2', async () => {
    await setCafe(1, { tags: ['filtre'] });
    await declared('u1', 1, day(2));
    let r = await evaluateBadges(db, 'u1', NOW);
    expect(r.progress['theme:liege:filtre']).toBeUndefined(); // un seul café filtre : pas de timbre
    await setCafe(2, { tags: ['filtre', 'specialty'] });
    r = await evaluateBadges(db, 'u1', NOW);
    expect(r.info['theme:liege:filtre']).toMatchObject({ name: 'Filtre', family: 'theme' });
    expect(r.awarded).not.toContain('theme:liege:filtre');
    await declared('u1', 2, day(2));
    expect(await awarded('u1')).toContain('theme:liege:filtre');
  });

  it('specialite : 10 cafés tagués « specialty », pas 9', async () => {
    for (let i = 1; i <= 10; i++) await setCafe(i, { tags: ['specialty'] });
    for (let i = 1; i <= 9; i++) await declared('u1', i, day(2));
    await declared('u1', 11, day(2)); // café sans le tag
    expect(await awarded('u1')).not.toContain('specialite');
    await declared('u1', 10, day(2));
    expect(await awarded('u1')).toContain('specialite');
  });

  it('grand-bonheur : premier avis publié ; un avis masqué ne compte pas', async () => {
    await review('u1', 1, 'hidden');
    expect(await awarded('u1')).not.toContain('grand-bonheur');
    await review('u1', 2);
    expect(await awarded('u1')).toContain('grand-bonheur');
  });

  it('one-more : 10 avis publiés sur 10 cafés ; 9 publiés et 1 masqué ne suffisent pas', async () => {
    for (let i = 1; i <= 9; i++) await review('u1', i);
    await review('u1', 10, 'hidden');
    expect(await awarded('u1')).not.toContain('one-more');
    await db.update(s.reviews).set({ status: 'published' }).where(eq(s.reviews.id, 'u1-r10'));
    expect(await awarded('u1')).toContain('one-more');
  });

  it('carnet-complet:liege : tous les timbres de quartier de la ville ; un quartier manquant bloque', async () => {
    for (const [i, q] of [[1, 'Outremeuse'], [2, 'Outremeuse'], [3, 'Guillemins'], [4, 'Guillemins'], [5, 'Sclessin']] as const) await setCafe(i, { quartier: q });
    for (const i of [1, 2, 3]) await declared('u1', i, day(2));
    let r = await evaluateBadges(db, 'u1', NOW);
    expect(r.progress['carnet-complet:liege']).toEqual({ current: 1, target: 2 }); // Sclessin (1 café) n'a pas de timbre
    expect(r.info['carnet-complet:liege']).toMatchObject({ name: 'Carnet complet', city: 'Liège', family: 'ville' });
    await declared('u1', 4, day(2));
    r = await evaluateBadges(db, 'u1', NOW);
    expect(r.awarded).toContain('carnet-complet:liege');
  });

  it('un badge v3 acquis n’est jamais retiré, même quand les visites disparaissent ; +50 une seule fois', async () => {
    const v = await confirmed('u1', 1, day(2));
    const r = await evaluateBadges(db, 'u1', NOW);
    expect(r.newly).toEqual(expect.arrayContaining(['bonjour-cafe', 'first-sip', 'premier-tampon']));
    expect(r.woffees).toBe(2 * WOFFEE_RULES.badge); // bonjour-cafe ne rapporte rien
    await deleteVisit(db, 'u1', v.id);
    const after = await evaluateBadges(db, 'u1', NOW);
    expect(after.progress['premier-tampon'].current).toBe(0);
    expect(after.awarded).toEqual(expect.arrayContaining(['premier-tampon', 'first-sip']));
    expect(after.newly).toEqual([]);
    const rows = await db.select().from(s.userBadges).where(eq(s.userBadges.userId, 'u1'));
    expect(rows.find((b) => b.badgeId === 'premier-tampon')?.ruleVersion).toBe(3);
  });

  describe('rebonjour : un second tampon confirmé le même jour, au moins 2 h après le premier', () => {
    const T0 = new Date('2026-12-21T08:10:00Z'); // 9 h 10 à Bruxelles
    const later = (min: number) => new Date(+T0 + min * 60_000);
    const stamp = (min: number, position: ReturnType<typeof at> | null = at(1), visitedOn = '2026-12-21') => addVisit(db, 'u1', { cafeId: 'k1', visitedOn, position }, later(min));
    const count = async () => (await db.select().from(s.visits).where(eq(s.visits.userId, 'u1'))).length;

    it('119 minutes : trop tôt ; 120 : gagné une seule fois, 50 woffees, toujours une seule visite', async () => {
      expect((await stamp(0)).back).toBe(false);
      await evaluateBadges(db, 'u1', T0);
      expect((await stamp(119)).back).toBe(false);
      const ok = await stamp(120); // l'essai trop tôt n'a pas décalé le départ
      expect(ok.back).toBe(true);
      expect(ok.woffees).toBe(0); // pas de woffees de visite pour le second tampon
      const was = await balance(db, 'u1');
      const r = await evaluateBadges(db, 'u1', later(120), { back: ok.back });
      expect(r.newly).toEqual(['rebonjour']);
      expect(badgeFamily('rebonjour')).toBe('habitudes');
      expect(await balance(db, 'u1') - was).toBe(WOFFEE_RULES.badge);
      expect(await count()).toBe(1);
      // Un retour de plus, le même jour : plus rien à gagner.
      const again = await stamp(300);
      const r2 = await evaluateBadges(db, 'u1', later(300), { back: again.back });
      expect(r2.newly).toEqual([]);
      expect(await balance(db, 'u1') - was).toBe(WOFFEE_RULES.badge);
      // Acquis : une évaluation ordinaire le garde, complet.
      const plain = await evaluateBadges(db, 'u1', NOW);
      expect(plain.awarded).toContain('rebonjour');
      expect(plain.progress.rebonjour).toEqual({ current: 1, target: 1 });
    });

    it('ne se gagne pas sans retour confirmé : geste sans position, position trop loin, évaluation ordinaire', async () => {
      await stamp(0);
      expect((await stamp(180, null)).back).toBe(false);
      expect((await stamp(180, { lat: LIEGE.lat + 1, lon: LIEGE.lon, accuracy: 5 })).back).toBe(false);
      const r = await evaluateBadges(db, 'u1', later(180));
      expect(r.awarded).not.toContain('rebonjour');
      expect(r.progress.rebonjour).toEqual({ current: 0, target: 1 });
    });

    it('les 2 h partent du premier tampon confirmé, pas d’une visite seulement notée', async () => {
      await stamp(0, null); // notée à 9 h 10
      expect((await stamp(180)).back).toBe(false); // confirmée à 12 h 10 : c'est le premier tampon
      expect((await stamp(299)).back).toBe(false);
      expect((await stamp(300)).back).toBe(true);
    });

    it('ticket du retour : celui du sticker, sans « Ton Ne passage ici »', async () => {
      const one = await stamp(0);
      await evaluateBadges(db, 'u1', T0);
      const ok = await stamp(120);
      const from = new Date();
      await evaluateBadges(db, 'u1', later(120), { back: ok.back });
      const t = await visitTicket(db, 'u1', 'k1', from, new Date(), 'fr', ok.id);
      expect(ok.id).toBe(one.id); // la même visite
      expect(t.back).toBe(true);
      expect(t.context).toEqual([]);
      expect(t.lines).toEqual([{ label: 'Sticker Rebonjour\u202f!', amount: WOFFEE_RULES.badge }]);
    });

    it('le lendemain, c’est une nouvelle visite, pas un retour', async () => {
      await stamp(0);
      expect((await stamp(24 * 60, at(1), '2026-12-22')).back).toBe(false);
      expect(await count()).toBe(2);
    });
  });
});
