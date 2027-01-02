// Gestion des sélections : droits, créneaux, heures difficiles, retrait. L'heure est figée par le cookie de développement.
import { eq } from 'drizzle-orm';
import { reset } from 'cloudflare:test';
import { beforeEach, describe, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { villes } from '../../src/domain/accueil';
import { aLAffiche, historique, lireSelection } from '../../src/domain/selections';
import { historiquePage, historyView } from '../../src/domain/gestion-view';
import { ecranSelection, ecranVille, gestesSelections } from '../../src/domain/selections-gestion';
import { POST } from '../../src/pages/api/gestion/selections';
import { callApp, cookieJar, type Call } from '../helpers/app';
import { NOW, seedUser, seedWorld } from '../helpers/fixtures';

const T0 = new Date('2026-12-30T09:00:00Z');
let db: Db, boss: Awaited<ReturnType<typeof seedUser>>, ada: typeof boss;
const cafe = async (id: string, cityId: string) => {
  await db.insert(s.cafes).values({ id, cityId, slug: id, name: `Café ${id}`, address: 'Rue', lat: 50.4, lon: 4.8, status: 'published', quartier: 'Centre', tags: ['patisserie'], createdAt: NOW, updatedAt: NOW });
  await db.insert(s.cafeMedia).values({ id: `m-${id}`, cafeId: id, r2Key: `cafes/${id}/1.webp`, sourceUrl: 'https://x.test', author: 'X', platform: 'site officiel', retrievedAt: NOW, position: 1 });
};
beforeEach(async () => {
  await reset(); db = await seedWorld(0);
  [boss, ada] = [await seedUser(db, 'boss', 'admin'), await seedUser(db, 'ada')];
  await db.insert(s.cities).values({ id: 'na', countryId: 'be', slug: 'namur', nameFr: 'Namur', lat: 50.4, lon: 4.8, status: 'published', updatedAt: NOW });
  for (const i of [1, 2, 3, 4, 5, 6]) await cafe(`l${i}`, 'lg');
  for (const i of [1, 2, 3, 4]) await cafe(`n${i}`, 'na');
});
const date = (k: string, j: number, m: number, a: number, heure: string, fois = ''): Record<string, string> => ({ [`${k}-j`]: `${j}`, [`${k}-m`]: `${m}`, [`${k}-a`]: `${a}`, [`${k}-heure`]: heure, ...(fois && { [`${k}-fois`]: fois }) });
const base = { ville: 'liege', theme: 'patisseries', titre: 'La pause', quand: 'date' };
const DU2AU4 = { ...date('debut', 2, 1, 2027, '9h'), ...date('fin', 4, 1, 2027, '18:00') };
const send = (form: NonNullable<Call['form']>, o: Call = {}, now = T0) => callApp(POST, { user: boss, form, cookies: cookieJar({ wc_maintenant: now.toISOString() }), ...o });
const row = async (id: string) => (await lireSelection(db, id))!.row;
const lu = async (id: string) => ({ id, lu: `${+(await row(id)).updatedAt}` });
const actions = async (id: string) => (await historique(db, id)).map((x) => x.action.replace('selection.', ''));
const ville = async (slug: string) => (await villes(db)).find((v) => v.slug === slug)!;

it('un membre, un gérant, un éditeur et un invité n’écrivent rien ; connexion de plus de 24 h : à confirmer, sans perdre la saisie', async () => {
  await db.insert(s.businessManagers).values({ id: 'bm', cafeId: 'l1', userId: 'ada', grantedAt: NOW } as typeof s.businessManagers.$inferInsert);
  const form = { action: 'publish', ...base, ...DU2AU4 };
  for (const user of [ada, { ...ada, role: 'editor' }]) expect(await send(form, { user })).toMatchObject({ status: 404, text: '' });
  expect((await send(form, { user: null })).status).toBe(401);
  expect(await send(form, { age: 25 })).toMatchObject({ status: 403, body: { error: 'confirmer' } });
  const back = await send(form, { age: 25, html: true });
  expect([back.status, decodeURIComponent(back.location!)]).toEqual([303, expect.stringMatching(/^\/fr\/connexion\/\?next=\/fr\/profil\/gestion\/selections\/nouvelle\/\?.*titre=La\+pause.*&erreur=confirmer$/)]);
  expect(await db.select().from(s.selections)).toEqual([]);
});

it('programmer : début inclus, fin exclue, à l’heure de la ville ; Namur ne bouge pas ; l’ordre des gestes est gardé', async () => {
  const { body } = await send({ action: 'publish', ...base, ...DU2AU4, epingle: ['l5', 'l2', ''], ecarte: 'l1', avant: 'on' });
  expect(body.message).toBe('Programmée à Liège, du samedi 2 janvier à 09:00 au lundi 4 janvier à 18:00.');
  expect(await row(body.id)).toMatchObject({ status: 'published', pinned: ['l5', 'l2'], excluded: ['l1'], featured: true, createdBy: 'boss', startsAt: new Date('2027-01-02T08:00:00Z'), endsAt: new Date('2027-01-04T17:00:00Z') });
  const at = async (iso: string, city = 'lg') => (await aLAffiche(db, city, new Date(iso))).edition?.id ?? null;
  expect([await at('2027-01-02T07:59:59Z'), await at('2027-01-02T08:00:00Z'), await at('2027-01-04T16:59:59Z'), await at('2027-01-04T17:00:00Z'), await at('2027-01-03T08:00:00Z', 'na')]).toEqual([null, body.id, body.id, null, null]);
  expect(await actions(body.id)).toEqual(['planned', 'created']);
  expect(await gestesSelections(db, { limit: 1 })).toMatchObject([{ action: 'selection.planned', title: 'La pause', city: 'Liège' }]);
  const first = (await gestesSelections(db, { limit: 1 }))[0];
  expect(await gestesSelections(db, { limit: 9, before: first.at })).toMatchObject([{ action: 'selection.created' }]);
});

it('collision : le brouillon est gardé, rien n’est écrasé, et le créneau libre se reprend tel quel', async () => {
  const un = (await send({ action: 'publish', ...base, titre: 'Première', ...DU2AU4 })).body.id, avant = await row(un);
  const form = { action: 'publish', ...base, titre: 'Seconde', ...date('debut', 3, 1, 2027, '08:00'), ...date('fin', 5, 1, 2027, '08:00') };
  const no = await send(form);
  expect(no).toMatchObject({ status: 422, body: { error: expect.stringContaining('« Première » occupe déjà ce créneau, du samedi 2 janvier à 09:00 au lundi 4 janvier à 18:00'), conflit: { id: un, propose: { startsAt: '2027-01-04T17:00:00.000Z', endsAt: '2027-01-06T17:00:00.000Z' } } } });
  const id = no.body.id;
  expect(await row(id)).toMatchObject({ status: 'draft', title: 'Seconde', startsAt: null });
  expect(await row(un)).toEqual(avant);
  // Sans JavaScript : retour sur le brouillon avec ses dates, et le bouton qui porte le créneau.
  const html = await send({ ...form, ...await lu(id) }, { html: true }), url = new URL(html.location!, 'https://x.test');
  expect([html.status, url.pathname, url.searchParams.get('debut-j'), url.searchParams.has('titre')]).toEqual([303, `/fr/profil/gestion/selections/${id}/`, '3', false]);
  const x = await ecranSelection(db, await ville('liege'), await row(id), url.searchParams, T0), p = x.conflit!.propose!;
  const repris = await ecranSelection(db, await ville('liege'), await row(id), new URLSearchParams({ creneau: `${+p.startsAt}-${+p.endsAt!}` }), T0);
  expect([repris.conflit, repris.dates.debut, repris.dates.fin]).toEqual([null, { jour: '2027-01-04', heure: '18:00', fois: '' }, { jour: '2027-01-06', heure: '18:00', fois: '' }]);
  expect((await row(id)).status).toBe('draft'); // reprendre le créneau n'écrit rien
  expect((await send({ ...form, titre: 'Ailleurs', ville: 'namur' })).status).toBe(200);
});

it('à l’affiche et trop longue : la seule issue proposée est de finir plus tôt', async () => {
  const live = (await send({ action: 'publish', ...base, quand: 'maintenant' })).body.id;
  expect((await aLAffiche(db, 'lg', T0)).edition?.id).toBe(live);
  await send({ action: 'publish', ...base, ...await lu(live), ...date('fin', 1, 1, 2027, '12:00') });
  await send({ action: 'publish', ...base, titre: 'Suivante', ...DU2AU4 });
  const no = await send({ action: 'publish', ...base, ...await lu(live), ...date('fin', 3, 1, 2027, '12:00') });
  expect(no.body.conflit.propose).toEqual({ startsAt: T0.toISOString(), endsAt: '2027-01-02T08:00:00.000Z' });
  expect(await row(live)).toMatchObject({ startsAt: T0, endsAt: new Date('2027-01-01T11:00:00Z') });
});

describe('heures difficiles', () => {
  it('heure absente, date impossible, fin avant le début, début passé, rien : refus sans rien écrire', async () => {
    for (const [f, text] of [
      [date('debut', 28, 3, 2027, '02:30'), 'n’existe pas à Liège'], [date('debut', 31, 2, 2027, '08:00'), 'pas une date complète'], [{}, 'Choisis le jour'],
      [{ ...date('debut', 4, 1, 2027, '08:00'), ...date('fin', 4, 1, 2027, '08:00') }, 'après le début'], [date('debut', 29, 12, 2026, '08:00'), 'déjà passé'],
    ] as const) expect(await send({ action: 'publish', ...base, ...f })).toMatchObject({ status: 422, body: { error: expect.stringContaining(text), fautes: expect.any(Array) } });
    expect(await db.select().from(s.selections)).toEqual([]);
  });
  it('heure double : on demande laquelle, puis on la garde', async () => {
    const f = { action: 'publish', ...base, ...date('debut', 31, 10, 2027, '02:30') };
    expect((await send(f)).body).toMatchObject({ error: expect.stringContaining('arrive deux fois'), fautes: [{ kind: 'double', first: '2027-10-31T00:30:00.000Z', second: '2027-10-31T01:30:00.000Z' }] });
    const { id } = (await send({ ...f, 'debut-fois': '2' })).body;
    expect((await row(id)).startsAt).toEqual(new Date('2027-10-31T01:30:00Z'));
    const x = await ecranSelection(db, await ville('liege'), await row(id), new URLSearchParams(), T0);
    expect([x.dates.debut.fois, x.dates.fautes]).toEqual(['2', []]);
  });
});

it('retrait immédiat, annulation, duplication ; une sélection retirée ne repart pas', async () => {
  const live = (await send({ action: 'publish', ...base, quand: 'maintenant' })).body.id;
  expect((await send({ action: 'withdraw', id: live }, {}, new Date(+T0 + 6e4))).body.message).toContain('Retirée');
  expect((await aLAffiche(db, 'lg', new Date(+T0 + 6e4))).edition).toBeNull();
  expect((await send({ action: 'withdraw', id: live })).status).toBe(422);
  expect((await send({ action: 'publish', ...base, ...await lu(live), ...DU2AU4 })).body.error).toContain('Duplique-la');
  const planned = (await send({ action: 'publish', ...base, ...DU2AU4 })).body.id;
  expect((await send({ action: 'withdraw', id: planned })).body.message).toContain('Programmation annulée');
  const copy = (await send({ action: 'duplicate', id: live })).body.id;
  expect(await row(copy)).toMatchObject({ status: 'draft', title: 'La pause', startsAt: null });
  const x = await ecranVille(db, await ville('liege'), T0);
  expect([x.enCours, x.prevues.length, x.brouillons.map((r) => r.id), x.finies.length, x.selection?.id]).toEqual([null, 0, [copy], 2, null]);
});

it('autre ville, adresse d’une autre ville, version périmée, action ou identifiant inconnus : refus', async () => {
  expect((await send({ action: 'save', ...base, epingle: 'n1' })).body.error).toContain('plus dans le guide');
  expect((await send({ action: 'save', ...base, theme: 'libre', epingle: ['l1', 'n1'] })).body.error).toContain('plus dans le guide');
  expect((await send({ action: 'save', ...base, ecarte: 'n1' })).status).toBe(200);
  expect((await db.select().from(s.selections))[0].excluded).toEqual([]);
  const id = (await send({ action: 'save', ...base })).body.id, old = await lu(id);
  expect((await send({ action: 'save', ...base, ...old, ville: 'namur' })).body.error).toContain('ne change pas de ville');
  expect((await send({ action: 'save', ...base, ...old, titre: 'Un' })).status).toBe(200);
  expect((await send({ action: 'save', ...base, ...old, titre: 'Deux' })).body.error).toContain('pendant que tu écrivais');
  expect((await row(id)).title).toBe('Un');
  expect((await send({ action: 'effacer', id })).status).toBe(422);
  expect((await send({ action: 'save', id: 'inconnue' })).status).toBe(404);
  expect((await send({ action: 'save', id: '../x' })).status).toBe(400);
  expect((await send({ action: 'save', ...base, ville: 'mons' })).body.error).toContain('pas publiée');
});

it('Historique : propositions et sélections mêlées, page après page, sans perte ni doublon ; l’app ne reçoit que les propositions', async () => {
  const id = (await send({ action: 'save', ...base })).body.id;
  await db.delete(s.auditLog);
  await db.insert(s.contributions).values({ id: 'c1', clientKey: 'cle-0001', userId: 'ada', cafeId: 'l1', kind: 'attribute', payload: { attribute: 'terrasse', value: 'yes' }, before: 'no', createdAt: NOW } as typeof s.contributions.$inferInsert);
  for (let i = 0; i < 70; i++) await db.insert(s.auditLog).values(i % 3
    ? { id: `a${i}`, actorId: 'boss', action: 'selection.edited', entity: 'selection', entityId: id, createdAt: new Date(+T0 + i) }
    : { id: `a${i}`, actorId: 'boss', action: 'contribution.review', entity: 'contribution', entityId: 'c1', createdAt: new Date(+T0 + i) });
  const un = await historiquePage(db), deux = await historiquePage(db, un.next!);
  expect([un.rows.length, deux.rows.length, deux.next]).toEqual([50, 20, null]);
  expect([...un.rows, ...deux.rows].map((r) => +r.at - +T0)).toEqual(Array.from({ length: 70 }, (_, i) => 69 - i));
  expect(un.rows[0]).toMatchObject({ kind: 'Équipement ou spécialité', name: 'Café l1' });
  expect(un.rows[1]).toMatchObject({ action: 'Corrigée', name: 'La pause', kind: 'Sélection, Liège', href: `/fr/profil/gestion/selections/${id}/` });
  expect((await historyView(db, 'boss')).decisions).toHaveLength(24);
});

describe('écran', () => {
  const ecran = async (q: Record<string, string> | [string, string][], id?: string, slug = 'liege') => ecranSelection(db, await ville(slug), id ? await row(id) : null, new URLSearchParams(q), T0);
  it('aperçu avant, pendant, après, sans rien écrire', async () => {
    const x = await ecran([...Object.entries({ ...base, ...DU2AU4 }), ['epingle', 'l5'], ['epingle', 'l2'], ['monter', 'l2'], ['ecarte', 'l1']]);
    expect(x.epinglees.map((a) => a.id)).toEqual(['l2', 'l5']);
    expect([x.apercu.avant.selection?.id, x.apercu.pendant.selection, x.apercu.apres?.selection?.id]).toEqual([null, expect.objectContaining({ id: 'apercu', title: 'La pause', n: 5 }), null]);
    expect(x.libres.map((a) => a.id)).toEqual(['l3', 'l4', 'l6']);
    expect(await db.select().from(s.selections)).toEqual([]);
  });
  it('une adresse fermée depuis dit pourquoi, et l’Accueil suit', async () => {
    const id = (await send({ action: 'publish', ...base, epingle: ['l5', 'l2'], quand: 'maintenant' })).body.id;
    await db.update(s.cafes).set({ status: 'temp_closed' }).where(eq(s.cafes.id, 'l5'));
    await db.update(s.cafes).set({ status: 'draft' }).where(eq(s.cafes.id, 'l2'));
    const x = await ecran({}, id);
    expect(x.epinglees).toEqual([{ id: 'l5', name: 'Café l5', refus: 'Cette adresse est fermée pour le moment.' }, { id: 'l2', name: 'Café l2', refus: 'Cette adresse n’est plus dans le guide de la ville.' }]);
    expect(x.souci).toContain('Café l5');
    expect(x.apercu.pendant.selection).toMatchObject({ id, n: 4 });
  });
  it('deux adresses : la une leur laisse la place, tous les jours', async () => {
    for (let d = 2; d < 9; d++) {
      const x = await ecran([...Object.entries({ ...base, theme: 'libre', ...date('debut', d, 1, 2027, '09:00'), ...date('fin', d + 1, 1, 2027, '09:00') }), ['epingle', 'l1'], ['epingle', 'l2']]);
      expect(x.apercu.pendant.selection).toMatchObject({ id: 'apercu', lien: 'paire', apercu: [{ id: 'l1' }, { id: 'l2' }] });
    }
  });
  it('changer de ville laisse ses adresses derrière', async () => {
    expect((await ecran([['ville', 'namur'], ['etait', 'liege'], ['titre', 'X'], ['theme', 'patisseries'], ['epingle', 'l1']], undefined, 'namur')).epinglees).toEqual([]);
  });
});
