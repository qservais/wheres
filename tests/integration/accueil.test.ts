// L'Accueil par ville : édition publique, vue du membre, sélections de la rédaction, et l'étanchéité entre Liège, Namur et Maastricht.
import { and, eq, notInArray } from 'drizzle-orm';
import { beforeEach, describe, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { accueilMembre, accueilPublic, lireEdition, lireVille, villes, type Reglages } from '../../src/domain/accueil';
import { aLAffiche, cacheJusqua, controler, corrigerSelection, creerSelection, dupliquerSelection, editionPublique, historique, lireSelection, publierSelection, retirerSelection, SelectionError, type Saisie } from '../../src/domain/selections';
import { membreView } from '../../src/domain/accueil-view';
import { GET as getAccueil } from '../../src/pages/api/accueil/[city].json';
import { GET as getMien } from '../../src/pages/api/me/accueil';
import { GET as getVilles } from '../../src/pages/api/villes.json';
import { callApp } from '../helpers/app';
import { NOW, seedUser, seedWorld } from '../helpers/fixtures';

const T0 = new Date('2026-12-30T09:00:00Z'), h = (n: number) => new Date(+T0 + n * 36e5), TZ = 'Europe/Brussels';
const ON: Reglages = { dhab: true, pres: true };
let db: Db;

async function cafe(id: string, cityId: string, o: Partial<typeof s.cafes.$inferInsert> = {}) {
  await db.insert(s.cafes).values({ id, cityId, slug: id, name: `Café ${id}`, address: 'Rue', lat: 50.4, lon: 4.8, status: 'published', quartier: 'Centre', tags: ['patisserie'], createdAt: NOW, updatedAt: NOW, ...o }).onConflictDoNothing();
  await db.insert(s.cafeMedia).values({ id: `m-${id}`, cafeId: id, r2Key: `cafes/${id}/1.webp`, sourceUrl: 'https://x.test', author: 'X', platform: 'site officiel', retrievedAt: NOW, position: 1 }).onConflictDoNothing();
  await db.insert(s.openingHours).values([0, 1, 2, 3, 4, 5, 6].map((weekday) => ({ cafeId: id, weekday, opens: '08:00', closes: '20:00', source: 'x', verifiedAt: NOW }))).onConflictDoNothing();
}
beforeEach(async () => {
  db = await seedWorld(0);
  // La base est la même d'un test à l'autre : on repart d'un guide intact, sans membre ni sélection.
  for (const t of [s.selections, s.auditLog, s.visits, s.favorites, s.userBadges, s.woffeeLedger, s.collectionItems, s.openingHours, s.cafeMedia, s.cafes]) await db.delete(t);
  await db.update(s.cities).set({ status: 'published' });
  await db.insert(s.countries).values({ id: 'nl', slug: 'pays-bas', nameFr: 'Pays-Bas', currency: 'EUR', status: 'published' }).onConflictDoNothing();
  await db.insert(s.cities).values([
    { id: 'na', countryId: 'be', slug: 'namur', nameFr: 'Namur', lat: 50.4, lon: 4.8, status: 'published', updatedAt: NOW },
    { id: 'ma', countryId: 'nl', slug: 'maastricht', nameFr: 'Maastricht', lat: 50.8, lon: 5.6, timezone: 'Europe/Amsterdam', status: 'published', updatedAt: NOW },
    { id: 'mo', countryId: 'be', slug: 'mons', nameFr: 'Mons', lat: 50.4, lon: 3.9, status: 'published', updatedAt: NOW },
  ]).onConflictDoNothing();
  for (const i of [1, 2, 3, 4, 5, 6]) await cafe(`l${i}`, 'lg');
  for (const i of [1, 2, 3, 4]) await cafe(`n${i}`, 'na');
  for (const i of [1, 2]) await cafe(`x${i}`, 'ma');
});
const ville = async (slug: string) => (await villes(db)).find((v) => v.slug === slug)!;
const edition = async (slug: string, now = T0) => lireEdition(db, await ville(slug), now);
const saisie = (o: Partial<Saisie> = {}): Saisie => ({ theme: 'patisseries', title: 'La pause sucrée', intro: null, pinned: [], excluded: [], featured: false, ...o });
const row = async (id: string) => (await lireSelection(db, id))!.row;

it('villes : publiées avec un café, avec leur pays et leur fuseau ; une ville vide ou retirée n’y est pas', async () => {
  const { body, res } = await callApp(getVilles);
  expect(body.cities.map((c: any) => [c.slug, c.countryName, c.cafeCount])).toEqual([['liege', 'Belgique', 6], ['namur', 'Belgique', 4], ['maastricht', 'Pays-Bas', 2]]);
  expect(body.cities[2]).toMatchObject({ timezone: 'Europe/Amsterdam', url: '/fr/pays-bas/maastricht/', stamp: expect.stringContaining('maastricht'), map: null });
  expect(res.headers.get('cache-control')).toBe('public, s-maxage=300');
  await db.update(s.cities).set({ status: 'draft' }).where(eq(s.cities.id, 'na'));
  expect((await villes(db)).map((v) => v.slug)).toEqual(['liege', 'maastricht']);
});

it('ville d’une page : l’adresse, puis le dernier choix et la dernière visite d’un membre ; un invité n’a que l’adresse', async () => {
  const de = async (q: string, cookie?: string, user?: { id: string }) => lireVille(db, { url: new URL(`https://x.test/fr/explore/${q}`), cookies: { get: () => (cookie ? { value: cookie } : undefined) }, locals: { user } });
  const nom = async (...a: Parameters<typeof de>) => (await de(...a))!.ville.slug;
  expect(await nom('')).toBe('liege');
  expect(await nom('?ville=namur')).toBe('namur');
  expect(await nom('?ville=inconnue')).toBe('liege');
  expect(await nom('', 'namur')).toBe('liege'); // la page d'un invité est la même pour tous
  const user = { id: 'u-ville' };
  await seedUser(db, user.id);
  await db.insert(s.visits).values({ id: 'v-ville', userId: user.id, cafeId: 'x1', visitedOn: '2026-12-29', confirmation: 'confirmed', createdAt: NOW, confirmedAt: NOW });
  expect(await nom('', undefined, user)).toBe('maastricht');
  expect(await nom('', 'namur', user)).toBe('namur');
  expect(await nom('?ville=liege', 'namur', user)).toBe('liege');
  expect(await de('?ville=namur')).toMatchObject({ plusieurs: true, param: 'namur' });
  // Une seule ville publiée : les adresses restent nues.
  await db.update(s.cities).set({ status: 'draft' }).where(notInArray(s.cities.id, ['lg']));
  expect(await de('')).toMatchObject({ plusieurs: false, param: null });
});

it('édition publique : que des cafés de la ville, chacun une seule fois ; petite ville sans sélection', async () => {
  for (const [slug, p] of [['liege', 'l'], ['namur', 'n'], ['maastricht', 'x']] as const) {
    const { body } = await callApp(getAccueil, { params: { city: slug } });
    const all = [...body.covers.map((c: any) => c.cafe), ...(body.selection?.cafes ?? []), ...(body.quartier ? [body.quartier.cafe] : [])];
    expect(all.length).toBeGreaterThan(0);
    expect(all.every((id: string) => id.startsWith(p))).toBe(true);
    const shown = [body.covers[0].cafe, ...(body.selection?.cafes ?? []), ...(body.quartier ? [body.quartier.cafe] : [])];
    expect(new Set(shown).size).toBe(shown.length);
  }
  expect((await callApp(getAccueil, { params: { city: 'maastricht' } })).body).toMatchObject({ selection: null, quartier: null });
  expect((await callApp(getAccueil, { params: { city: 'mons' } })).status).toBe(404);
});

describe('sélections', () => {
  const publier = async (city: string, o: Partial<Saisie>, from: Date, to: Date | null, now = T0) => {
    const id = await creerSelection(db, 'chef', city, saisie(o), now);
    await publierSelection(db, 'chef', await row(id), { startsAt: from, endsAt: to }, TZ, now);
    return id;
  };
  it('début inclus, fin exclue, puis retour à l’automatique ; les autres villes ne bougent pas', async () => {
    const id = await publier('lg', { title: 'Le dossier', pinned: ['l5', 'l2'], excluded: ['l1'] }, h(1), h(3));
    const at = async (now: Date) => accueilPublic(await edition('liege', now)).selection;
    expect((await at(new Date(+h(1) - 1)))?.id).toBeNull();
    expect(await at(h(1))).toMatchObject({ id, title: 'Le dossier', n: 5, lien: 'page' });
    expect((await at(h(1)))!.cafes.slice(0, 2).map((c) => c.id)).toEqual(['l5', 'l2']);
    expect((await at(new Date(+h(3) - 1)))?.id).toBe(id);
    expect((await at(h(3)))?.id).toBeNull();
    expect(accueilPublic(await edition('namur', h(2))).selection?.id).toBeNull();
    expect(await editionPublique(db, 'lg', id, h(2))).toMatchObject({ id });
    expect(await editionPublique(db, 'lg', id, h(3))).toBeNull();
    expect(await editionPublique(db, 'na', id, h(2))).toBeNull();
  });
  it('le cache s’arrête à la prochaine borne', async () => {
    await publier('lg', {}, new Date(+T0 + 90_000), h(3));
    const { next } = await aLAffiche(db, 'lg', T0);
    expect(cacheJusqua(next, T0)).toBe('public, s-maxage=90');
    expect(cacheJusqua(null, T0)).toBe('public, s-maxage=300');
    expect((await aLAffiche(db, 'na', T0)).next).toBeNull();
  });
  it('la route publique : le cache suit la fin de la sélection, et un cookie de membre n’y change rien', async () => {
    const now = new Date(), user = await seedUser(db, 'ida');
    await publier('lg', { title: 'Bornée' }, new Date(+now - 1000), new Date(+now + 60_000), new Date(+now - 1000));
    const lire = async (o: object) => { const { res, body } = await callApp(getAccueil, { params: { city: 'liege' }, ...o }); return [Number(/s-maxage=(\d+)/.exec(res.headers.get('cache-control')!)![1]), body] as const; };
    const [age, invite] = await lire({}), [, membre] = await lire({ user });
    expect(age).toBeLessThanOrEqual(60);
    expect(invite.selection.title).toBe('Bornée');
    expect(invite.selection.list?.length ?? null).toBe(invite.selection.url?.includes('/selections/') ? invite.selection.count : null); // l'app dessine la page du dossier
    expect(invite.selection.pose).toMatch(/^\d\d-[a-z-]+$/);
    // Un mot par café, dans l'ordre de la page ; un café sans texte n'a pas de ligne.
    await db.update(s.cafes).set({ editorialFr: 'Un comptoir minuscule. Et une suite.' }).where(eq(s.cafes.id, 'l3'));
    expect(invite.selection.notes).toEqual([]);
    expect((await lire({}))[1].selection.notes).toEqual([{ cafe: 'l3', text: 'Un comptoir minuscule.' }]);
    expect((await callApp(getMien, { user, query: '?ville=liege' })).body.selection.notes).toEqual([{ cafe: 'l3', text: 'Un comptoir minuscule.' }]);
    expect(membre).toEqual(invite);
  });
  it('une paire à l’affiche : la une ne prend jamais une de ses adresses ; deux cafés en tout, elle s’affiche quand même', async () => {
    await publier('lg', { theme: null, title: 'Paire', pinned: ['l1', 'l2'] }, T0, null);
    for (let d = 0; d < 12; d++) {
      const a = accueilPublic(await edition('liege', h(24 * d)));
      expect(a.selection).toMatchObject({ title: 'Paire', lien: 'paire' });
      expect(['l1', 'l2']).not.toContain(a.une[0].cafe.id);
    }
    await publier('na', { theme: null, title: 'Tout Namur', pinned: ['n1', 'n2'] }, T0, null);
    await db.update(s.cafes).set({ status: 'draft' }).where(and(eq(s.cafes.cityId, 'na'), notInArray(s.cafes.id, ['n1', 'n2'])));
    expect(accueilPublic(await edition('namur', h(1))).selection?.title).toBe('Tout Namur');
  });
  it('un brouillon ne sort jamais ; retiré, il s’en va tout de suite', async () => {
    const id = await creerSelection(db, 'chef', 'lg', saisie({ title: 'Secret' }), T0);
    expect(JSON.stringify((await callApp(getAccueil, { params: { city: 'liege' } })).body)).not.toContain('Secret');
    expect(await editionPublique(db, 'lg', id, T0)).toBeNull();
    await publierSelection(db, 'chef', await row(id), { startsAt: T0, endsAt: null }, TZ, T0);
    expect((await aLAffiche(db, 'lg', T0)).edition?.id).toBe(id);
    await retirerSelection(db, 'chef', await row(id), h(1));
    expect((await aLAffiche(db, 'lg', h(1))).edition).toBeNull();
    await expect(publierSelection(db, 'chef', await row(id), { startsAt: h(2), endsAt: null }, TZ, h(1))).rejects.toThrow(SelectionError);
    expect((await historique(db, id)).map((x) => x.action).sort()).toEqual(['selection.created', 'selection.published', 'selection.withdrawn']);
  });
  it('collision dans la même ville : refusée sans rien écrire, avec un créneau à la suite', async () => {
    await publier('lg', { title: 'Première' }, h(1), h(3));
    const id = await creerSelection(db, 'chef', 'lg', saisie({ title: 'Seconde' }), T0);
    const err: SelectionError = await publierSelection(db, 'chef', await row(id), { startsAt: h(2), endsAt: h(4) }, TZ, T0).then(() => { throw new Error('acceptée'); }, (e) => e);
    expect(err).toBeInstanceOf(SelectionError);
    expect(err.message).toContain('« Première »');
    expect(err.conflit?.propose).toEqual({ startsAt: h(3), endsAt: h(5) });
    expect(await row(id)).toMatchObject({ status: 'draft', startsAt: null });
    expect((await historique(db, id)).map((x) => x.action)).toEqual(['selection.created']);
    await publierSelection(db, 'chef', await row(id), err.conflit!.propose!, TZ, T0);
    await publier('na', {}, h(1), h(3)); // une autre ville : aucun conflit
  });
  it('corriger : refuse une version périmée ; dupliquer donne un brouillon', async () => {
    const id = await creerSelection(db, 'chef', 'lg', saisie(), T0), r = await row(id);
    await corrigerSelection(db, 'chef', r, saisie({ title: 'Un' }), +r.updatedAt, h(1));
    await expect(corrigerSelection(db, 'autre', r, saisie({ title: 'Deux' }), +r.updatedAt, h(2))).rejects.toThrow('entre-temps');
    expect(await row(id)).toMatchObject({ title: 'Un' });
    expect(await row(await dupliquerSelection(db, 'chef', await row(id), h(3)))).toMatchObject({ title: 'Un', status: 'draft', startsAt: null });
  });
  it('contrôle : doublon, autre ville, thème absent, titre trop long', async () => {
    const { cafes, day } = await edition('liege');
    const no = (o: Partial<Saisie>) => () => controler(saisie(o), cafes, day);
    expect(no({ pinned: ['l1', 'l1'] })).toThrow('deux fois');
    expect(no({ pinned: ['l1'], excluded: ['l1'] })).toThrow('à la fois');
    expect(no({ pinned: ['n1'] })).toThrow('plus dans le guide');
    expect(no({ theme: 'matcha', pinned: ['l1'] })).toThrow('ne porte pas ce thème');
    expect(no({ title: 'x'.repeat(37) })).toThrow('36');
    expect(no({ theme: null, pinned: ['l1'] })).toThrow('dossier libre');
    expect(controler(saisie({ title: '  La   pause ', excluded: ['l1', 'n1'] }), cafes, day)).toMatchObject({ title: 'La pause', excluded: ['l1'] });
  });
  it('une adresse dépubliée est remplacée par une autre de la même ville', async () => {
    await publier('lg', { pinned: ['l5', 'l2'] }, T0, null);
    await db.update(s.cafes).set({ status: 'draft' }).where(eq(s.cafes.id, 'l5'));
    const sel = accueilPublic(await edition('liege', h(1))).selection!;
    expect(sel.cafes[0].id).toBe('l2');
    expect(sel.cafes.map((c) => c.id)).not.toContain('l5');
    expect(sel.n).toBe(5);
  });
});

describe('membre', () => {
  const visite = (id: string, userId: string, cafeId: string, at: Date, confirmed = true) => db.insert(s.visits).values({ id, userId, cafeId, visitedOn: at.toISOString().slice(0, 10), confirmation: confirmed ? 'confirmed' : 'declared', confirmedAt: confirmed ? at : null, createdAt: at });
  it('invité de l’app : rien de personnel ; ville inconnue : 404', async () => {
    expect((await callApp(getMien, { query: '?ville=liege' })).body).toEqual({ signedIn: false });
    const user = await seedUser(db, 'zoe');
    expect((await callApp(getMien, { user, query: '?ville=mons' })).status).toBe(404);
    const { res, body } = await callApp(getMien, { user, query: '?ville=namur' });
    expect(res.headers.get('cache-control')).toBe('private, no-store');
    expect(body).toMatchObject({ signedIn: true, city: 'namur', front: 'magazine', suggestion: null, reminder: { kind: 'premier' } });
  });
  it('« Dans ton carnet » dure deux heures pile et ne réclame rien ; première visite et retour ; un bon qui finit reste', async () => {
    const me = await seedUser(db, 'rose'), min = (n: number) => new Date(+T0 + n * 60_000);
    const lire = async (now: Date) => accueilMembre(db, me, await edition('liege', now), ON);
    // Le quartier est presque fini : l'objectif existe, il se tait pendant deux heures.
    await db.insert(s.collections).values({ id: 'ref-lg', slug: 'liege-reference', kind: 'city_reference', cityId: 'lg', version: 1, titleFr: 'Liège' }).onConflictDoNothing();
    await db.update(s.cafes).set({ quartier: 'Outremeuse' }).where(eq(s.cafes.cityId, 'lg'));
    await db.insert(s.collectionItems).values(['l1', 'l2', 'l3', 'l4', 'l5', 'l6'].map((cafeId) => ({ collectionId: 'ref-lg', version: 1, cafeId }))).onConflictDoNothing();
    for (const i of [2, 3, 4, 5]) await visite(`d${i}`, 'rose', `l${i}`, new Date(+T0 - (40 + i) * 864e5), false);
    await visite('r1', 'rose', 'l1', T0);
    expect(await lire(min(119))).toMatchObject({ une: 'carnet', rappel: null, tampon: { premier: true, passages: 1, jusqua: min(120) } });
    const apres = await lire(min(120));
    expect([apres.une, apres.tampon]).toEqual(['magazine', null]);
    expect(apres.rappel?.kind).toBe('objectif'); // l'objectif revient avec la une ordinaire
    await visite('r2', 'rose', 'l1', h(24));
    expect(await lire(new Date(+h(24) + 119 * 60_000))).toMatchObject({ une: 'carnet', rappel: null, tampon: { premier: false, passages: 2 } });
    // À la même seconde, un bon qui finit dans trois jours, lui, se rappelle : il ne demande pas une visite de plus, il évite de la perdre.
    await db.insert(s.offers).values({ id: 'o-rose', cafeId: 'l2', title: 'Un cookie', cost: 10, stock: 5 });
    await db.insert(s.redemptions).values({ id: 'b-rose', offerId: 'o-rose', userId: 'rose', code: 'ROSE-ROSE', createdAt: NOW, title: 'Un cookie', expiresAt: h(24 * 4) });
    expect(await lire(new Date(+h(24) + 60_000))).toMatchObject({ une: 'carnet', rappel: { kind: 'bon', id: 'b-rose' } });
  });
  it('masquée pour aujourd’hui : le magazine sait qu’il peut la rappeler ; sans habitude, il n’en dit rien', async () => {
    const me = await seedUser(db, 'lou');
    const lire = async (r: Reglages) => accueilMembre(db, me, await edition('liege'), r);
    expect(await lire({ dhab: false, masquee: true, pres: true })).toMatchObject({ une: 'magazine', masquee: false });
    for (const [i, d] of [7, 14, 21].entries()) await visite(`q${i}`, 'lou', 'l1', new Date(+T0 - d * 864e5));
    expect(await lire({ dhab: false, masquee: true, pres: true })).toMatchObject({ une: 'magazine', envies: null, masquee: true });
    expect(await lire({ dhab: false, pres: true })).toMatchObject({ masquee: false }); // coupée pour de bon : c'est l'affaire des Paramètres
  });
  it('habitude : à Liège seulement ; coupée, elle disparaît ; le tampon frais passe devant', async () => {
    const me = await seedUser(db, 'max');
    for (const [i, d] of [7, 14, 21].entries()) await visite(`v${i}`, 'max', 'l1', new Date(+T0 - d * 864e5));
    const lire = async (slug: string, now = T0, r = ON, escale = false) => accueilMembre(db, me, await edition(slug, now), r, escale);
    const m = await lire('liege');
    expect(m).toMatchObject({ une: 'dhab', envies: { dhab: { cafeId: 'l1' }, phrase: 'Ton café du mercredi matin.' } });
    const haut = [m.envies!.dhab.cafeId, m.envies!.different?.cafeId, m.envies!.surprise?.cafeId, ...m.selection?.apercu.map((c) => c.id) ?? [], m.quartier?.cafe.id].filter(Boolean);
    expect(new Set(haut).size).toBe(haut.length);
    expect((await lire('liege', T0, { ...ON, dhab: false })).une).toBe('magazine');
    expect((await lire('namur')).une).toBe('magazine');
    expect((await lire('namur', T0, ON, true)).une).toBe('escale');
    await visite('v9', 'max', 'l1', new Date(+T0 - 10 * 60_000));
    expect(await lire('liege')).toMatchObject({ une: 'carnet', tampon: { heure: '09:50', premier: false, passages: 4 } });
    expect((await lire('namur')).une).toBe('magazine');
  });
  it('visite répétée : pas une adresse de plus ; première visite : une de plus', async () => {
    const me = await seedUser(db, 'lea');
    await db.insert(s.collections).values({ id: 'ref-lg', slug: 'liege-reference', kind: 'city_reference', cityId: 'lg', version: 1, titleFr: 'Liège' }).onConflictDoNothing();
    await db.insert(s.collectionItems).values(['l1', 'l2', 'l3', 'l4', 'l5', 'l6'].map((cafeId) => ({ collectionId: 'ref-lg', version: 1, cafeId }))).onConflictDoNothing();
    await visite('a1', 'lea', 'l1', new Date(+T0 - 60 * 60_000));
    expect((await accueilMembre(db, me, await edition('liege'), ON)).tampon).toMatchObject({ premier: true, progres: { visited: 1, total: 6 } });
    await visite('a2', 'lea', 'l1', new Date(+T0 + 23 * 36e5));
    expect((await accueilMembre(db, me, await edition('liege', h(24)), ON)).tampon).toMatchObject({ premier: false, passages: 2, progres: { visited: 1, total: 6 } });
  });
  it('les cafés photographiés par Quentin passent devant, pour l’invité, l’app et un membre qui les a déjà vus', async () => {
    await db.update(s.cafeMedia).set({ rights: 'quentin' }).where(eq(s.cafeMedia.cafeId, 'l4'));
    await db.update(s.cafeMedia).set({ rights: 'quentin' }).where(eq(s.cafeMedia.cafeId, 'l5'));
    // Une photo de Quentin plus loin dans la galerie ne compte pas : c'est la couverture qu'on voit à la une.
    await db.insert(s.cafeMedia).values({ id: 'm-l1b', cafeId: 'l1', r2Key: 'cafes/l1/2.webp', sourceUrl: 'https://x.test', author: 'X', platform: 'x', retrievedAt: NOW, position: 2, rights: 'quentin' });
    const me = await seedUser(db, 'zoe');
    for (const i of [1, 4, 5]) await visite(`z${i}`, 'zoe', `l${i}`, new Date(+T0 - 40 * 864e5 - i * 864e5), false);
    const vus: string[] = [];
    for (let d = 5; d < 11; d++) { // après le Nouvel An, férié sans horaires confirmés
      const e = await edition('liege', h(24 * d)), une = accueilPublic(e).une[0].cafe.id;
      expect((await accueilMembre(db, me, e, { dhab: false, pres: false })).couverture!.cafe.id).toBe(une);
      vus.push(une);
    }
    expect(vus).toEqual(vus.map((_, i) => vus[i % 2]));
    expect(new Set(vus)).toEqual(new Set(['l4', 'l5']));
    // Une seule photo de Quentin, les autres adresses déjà visitées : le membre ne la revoit pas deux jours de suite.
    await db.update(s.cafeMedia).set({ rights: null }).where(eq(s.cafeMedia.cafeId, 'l5'));
    for (const i of [2, 3, 6]) await visite(`z${i}`, 'zoe', `l${i}`, new Date(+T0 - 50 * 864e5 - i * 864e5), false);
    const seule: string[] = [];
    for (let d = 5; d < 11; d++) seule.push((await accueilMembre(db, me, await edition('liege', h(24 * d)), { dhab: false, pres: false })).couverture!.cafe.id);
    expect(seule.filter((id) => id === 'l4')).toHaveLength(3);
    expect(seule.filter((id, i) => id === seule[i - 1])).toEqual([]);
  });
  it('objectif : le café qui manque au quartier, jamais un sticker montré comme acquis', async () => {
    const me = await seedUser(db, 'tom');
    await db.insert(s.collections).values({ id: 'ref-lg', slug: 'liege-reference', kind: 'city_reference', cityId: 'lg', version: 1, titleFr: 'Liège' }).onConflictDoNothing();
    await db.update(s.cafes).set({ quartier: 'Outremeuse' }).where(eq(s.cafes.cityId, 'lg'));
    await db.insert(s.collectionItems).values(['l1', 'l2', 'l3', 'l4', 'l5', 'l6'].map((cafeId) => ({ collectionId: 'ref-lg', version: 1, cafeId }))).onConflictDoNothing();
    for (const i of [1, 2, 3, 4, 5]) await visite(`t${i}`, 'tom', `l${i}`, new Date(+T0 - 40 * 864e5 - i * 864e5), false);
    const m = await accueilMembre(db, me, await edition('liege'), ON);
    expect(m.rappel).toMatchObject({ kind: 'objectif', reste: 1, id: 'quartier:liege:outremeuse', cafe: { id: 'l6' } });
    expect(m.couverture?.cafe.id).not.toBe('l6'); // la seule adresse jamais visitée est déjà dans le rappel
    const montrees = [m.couverture!.cafe.id, 'l6', ...m.selection?.apercu.map((c) => c.id) ?? [], m.quartier?.cafe.id].filter(Boolean);
    expect(new Set(montrees).size).toBe(montrees.length);
    expect(membreView(await edition('liege'), m).stamp).toBeNull(); // aucun sticker annoncé comme gagné
  });
  it('« À deux pas » : la liste de l’appareil, vide si le réglage est coupé', async () => {
    const me = await seedUser(db, 'ana');
    await db.insert(s.favorites).values([{ userId: 'ana', cafeId: 'l2', createdAt: NOW }, { userId: 'ana', cafeId: 'n1', createdAt: NOW }]);
    const at = async (slug: string, r = ON) => (await accueilMembre(db, me, await edition(slug), r)).deuxPas.map((p) => p.id);
    expect(await at('liege')).toEqual(['l2']);
    expect(await at('namur')).toEqual(['n1']);
    expect(await at('liege', { ...ON, pres: false })).toEqual([]);
  });
});
