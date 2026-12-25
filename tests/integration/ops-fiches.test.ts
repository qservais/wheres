import { reset } from 'cloudflare:test';
import { eq } from 'drizzle-orm';
import { beforeEach, describe, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { groupsOf } from '../../src/domain/cafe-groups';
import { annuler, execute, simulate, type Args } from '../../src/domain/ops/engine';
import { readWeek } from '../../src/domain/ops/fiches';
import { LECTURES } from '../../src/domain/ops/lecture';
import { OPERATIONS } from '../../src/domain/ops/operations';
import { COPIE, copier } from '../../scripts/ops/_copie';
import { seedUser, seedWorld } from '../helpers/fixtures';

let db: Db;
beforeEach(async () => { await reset(); db = await seedWorld(3); });

const op = (name: string) => OPERATIONS.find((o) => o.name === name)!;
const sim = (name: string, args: Args) => simulate(db, op(name), args);
const go = async (name: string, args: Args) => execute(db, op(name), args, { channel: 'mac', code: (await sim(name, args)).code });
const undo = async (id: string) => execute(db, annuler, { id }, { channel: 'mac', code: (await simulate(db, annuler, { id })).code });
const no = (name: string, args: Args, why: RegExp) => expect(sim(name, args)).rejects.toThrow(why);
const cafe = async (id = 'k1') => (await db.select().from(s.cafes).where(eq(s.cafes.id, id)).get())!;
const hours = async () => (await db.select().from(s.openingHours).orderBy(s.openingHours.weekday, s.openingHours.opens)).map((h) => `${h.weekday} ${h.opens}-${h.closes}`);
const logs = () => db.select().from(s.auditLog);
const SRC = 'https://cafe.example/horaires';
const WEEK = 'lun-ven 8h-18h; sam 09:00-12:00,13:30-17:00; dim fermé';
const soon = (days: number) => new Date(Date.now() + days * 86_400_000).toISOString().slice(0, 10);
const manager = async () => { await seedUser(db, 'g'); await db.insert(s.businessManagers).values({ userId: 'g', cafeId: 'k1', grantedAt: new Date() } as never); };

describe('horaires', () => {
  it('lit les jours et refuse ce qui est ambigu', () => {
    expect(readWeek('mardi 7:30-16h')).toEqual(new Map([[1, [{ opens: '07:30', closes: '16:00' }]]]));
    for (const bad of ['', 'lundredi 8-9; lun 8-10', 'ven-lun 08:00-18:00', 'lun 08:00', 'lun 25:00-26:00', 'lun 08:00-13:00,12:00-18:00', 'lun 1-2,3-4,5-6', 'lun ouvert', 'lunven 8-18', 'lundredi 8-9', 'mars 8-9']) expect(() => readWeek(bad), bad).toThrow();
    expect(readWeek('ven 18:00-02:00').get(4)).toEqual([{ opens: '18:00', closes: '02:00' }]);
  });
  it('ne change que les jours cités ; une fiche sans horaire demande la semaine ; annuler rend les lignes exactes', async () => {
    await no('cafe horaires', { cafe: 'cafe-1', jours: 'lun 8-9', source: SRC }, /sept jours/);
    await go('cafe horaires', { cafe: 'cafe-1', jours: WEEK, source: SRC });
    const was = await hours();
    expect(was).toEqual(['0 08:00-18:00', '1 08:00-18:00', '2 08:00-18:00', '3 08:00-18:00', '4 08:00-18:00', '5 09:00-12:00', '5 13:30-17:00']);
    expect(await go('cafe horaires', { cafe: 'cafe-1', jours: WEEK, source: SRC })).toMatchObject({ inchange: true });
    const { historique } = await go('cafe horaires', { cafe: 'cafe-1', jours: 'lun fermé; sam 09:00-13:00', source: 'appel au café' });
    expect(await hours()).toEqual(['1 08:00-18:00', '2 08:00-18:00', '3 08:00-18:00', '4 08:00-18:00', '5 09:00-13:00']);
    await undo(historique!);
    expect(await hours()).toEqual(was);
    await no('cafe horaires', { cafe: 'cafe-1', jours: WEEK }, /source/);
  });
});

describe('dates particulières', () => {
  it('une ligne par date, modifiée en place, retirée, annulée ; passée ou impossible : refusée', async () => {
    const day = soon(10), a = { cafe: 'cafe-1', date: day, source: SRC }, all = () => db.select().from(s.openingExceptions);
    await go('cafe date', { ...a, ferme: 'oui' });
    await go('cafe date', { ...a, heures: '10h-16h' });
    expect(await all()).toMatchObject([{ date: day, closed: false, opens: '10:00', closes: '16:00', status: 'approved' }]);
    const { historique } = await go('cafe date', { cafe: 'cafe-1', date: day, retirer: 'oui' });
    expect(await all()).toHaveLength(0);
    await undo(historique!);
    expect(await all()).toHaveLength(1);
    await no('cafe date', { ...a, date: '2020-01-01', ferme: 'oui' }, /passée/);
    await no('cafe date', { ...a, date: '2099-02-31', ferme: 'oui' }, /AAAA/);
    await no('cafe date', { ...a, ferme: 'oui', retirer: 'oui' }, /un seul/);
    await no('cafe date', a, /un seul/);
  });
  it('la note du gérant reste sur la fiche et n’entre ni dans la simulation ni dans l’historique', async () => {
    const day = soon(5), args = { cafe: 'cafe-1', date: day, ferme: 'oui', source: SRC };
    await db.insert(s.openingExceptions).values({ id: 'x', cafeId: 'k1', date: day, closed: false, opens: '10:00', closes: '12:00', note: 'Anniversaire de Léa', source: 'owner', status: 'approved' });
    await no('cafe date', { cafe: 'cafe-1', date: day, retirer: 'oui' }, /gérant/);
    expect(JSON.stringify(await sim('cafe date', args))).not.toContain('Léa');
    const { historique } = await go('cafe date', args);
    await undo(historique!);
    expect(await db.select().from(s.openingExceptions)).toMatchObject([{ id: 'x', closed: false, note: 'Anniversaire de Léa', source: 'owner' }]);
    expect(JSON.stringify(await logs())).not.toContain('Léa');
  });
});

describe('annuler ne fabrique pas un état qui n’a jamais existé', () => {
  it('horaires : un jour réécrit depuis, même sur un autre créneau, bloque l’annulation', async () => {
    await go('cafe horaires', { cafe: 'cafe-1', jours: WEEK, source: SRC });
    const { historique } = await go('cafe horaires', { cafe: 'cafe-1', jours: 'lun fermé', source: SRC });
    await db.insert(s.openingHours).values({ cafeId: 'k1', weekday: 0, opens: '10:00', closes: '16:00', source: 'owner', verifiedAt: new Date() });
    await expect(undo(historique!)).rejects.toThrow(/ont changé/);
    expect((await hours())[0]).toBe('0 10:00-16:00');
  });
  it('horaires : un seul des deux créneaux corrigé s’annule, et l’annulation aussi', async () => {
    await go('cafe horaires', { cafe: 'cafe-1', jours: WEEK, source: SRC });
    const was = await hours(), { historique } = await go('cafe horaires', { cafe: 'cafe-1', jours: 'sam 09:00-12:00,14:00-17:00', source: SRC }), changed = await hours();
    const back = await undo(historique!);
    expect(await hours()).toEqual(was);
    await undo(back.historique!);
    expect(await hours()).toEqual(changed);
  });
  it('date : remplie depuis, elle n’est pas doublée ; celle du gérant ne se retire pas par un détour', async () => {
    const day = soon(8), a = { cafe: 'cafe-1', date: day, source: SRC };
    await db.insert(s.openingExceptions).values({ id: 'c', cafeId: 'k1', date: day, closed: true, source: SRC, createdBy: 'claude-ops', status: 'approved' });
    const { historique } = await go('cafe date', { ...a, retirer: 'oui' }), back = await undo(historique!);
    expect((await db.select().from(s.openingExceptions))[0].createdBy).toBe('claude-ops');
    const again = await undo(back.historique!);
    await go('cafe date', { ...a, heures: '10:00-16:00' });
    await expect(undo(again.historique!)).rejects.toThrow(/remplie/);
    expect(await db.select().from(s.openingExceptions)).toHaveLength(1);
    await manager();
    await db.update(s.openingExceptions).set({ createdBy: 'g' });
    await no('cafe date', { ...a, retirer: 'oui' }, /gérant/);
  });
  it('enseigne : la défaire est refusé si d’autres adresses l’ont rejointe', async () => {
    const { historique } = await go('cafe enseigne', { cafe: 'cafe-1', enseigne: 'chaine', nom: 'Chaîne' });
    await go('cafe enseigne', { cafe: 'cafe-2', enseigne: 'chaine' });
    await expect(undo(historique!)).rejects.toThrow(/rejoint/);
    expect(await db.select().from(s.cafeGroupMembers)).toHaveLength(2);
  });
});

describe('lieu, pastilles, enseigne', () => {
  it('déménager garde page, identifiant et visites ; hors ville et quartier inconnu refusés', async () => {
    await seedUser(db, 'u1');
    await db.insert(s.visits).values({ id: 'v', userId: 'u1', cafeId: 'k1', visitedOn: '2026-12-01', confirmation: 'declared', createdAt: new Date() });
    const was = await cafe(), a = { cafe: 'cafe-1', adresse: 'Rue Neuve 9', cp: '4000', lat: String(was.lat + 0.002), lon: String(was.lon), source: SRC };
    await no('cafe demenager', { ...a, lat: '48.85' }, /hors de Liège/);
    await no('cafe demenager', { ...a, lat: '0x32' }, /nombre/);
    await no('cafe demenager', { ...a, quartier: 'Nulle part' }, /inconnu/);
    expect(await sim('cafe demenager', a)).toMatchObject({ sensible: true, code: expect.any(String) });
    const { historique } = await go('cafe demenager', a);
    expect(await cafe()).toMatchObject({ id: 'k1', slug: 'cafe-1', address: 'Rue Neuve 9', postalCode: '4000', coordsSource: SRC });
    expect(await db.select().from(s.visits)).toHaveLength(1);
    await undo(historique!);
    expect({ ...await cafe(), updatedAt: 0 }).toEqual({ ...was, updatedAt: 0 });
  });
  it('quartier : une faute de frappe est refusée, un nouveau quartier demande l’accord', async () => {
    await no('cafe quartier', { cafe: 'cafe-1', quartier: 'Le Caré' }, /inconnu/);
    const a = { cafe: 'cafe-1', quartier: 'Le Carré', nouveau: 'oui' };
    await expect(execute(db, op('cafe quartier'), a, { channel: 'mac' })).rejects.toThrow(/sensible/);
    await go('cafe quartier', a);
    expect(await sim('cafe quartier', { cafe: 'cafe-2', quartier: 'Le Carré' })).toMatchObject({ sensible: false });
    expect((await cafe()).quartier).toBe('Le Carré');
    await no('cafe quartier', { cafe: 'cafe-3', quartier: 'Le carré', nouveau: 'oui' }, /Même page/);
    await db.update(s.cafes).set({ quartier: 'Outremeuse' });
    await db.update(s.cafes).set({ status: 'draft', quartier: 'Centre' }).where(eq(s.cafes.id, 'k3'));
    expect(await sim('cafe quartier', { cafe: 'cafe-1', quartier: 'Centre' })).toMatchObject({ sensible: false });
    await db.update(s.cafes).set({ status: 'published', quartier: 'Outremeuse' });
    await db.insert(s.cafes).values({ ...(await cafe()), id: 'k9', slug: 'cafe-9', status: 'draft', quartier: 'Centre' });
    expect(await sim('cafe quartier', { cafe: 'cafe-1', quartier: 'Centre' })).toMatchObject({ sensible: true, avertissements: [expect.stringMatching(/disparaît/)] });
  });
  it('pastille : ajoutée une fois, retirée, annulable, avec sa source', async () => {
    const a = { cafe: 'cafe-1', pastille: 'chiens', source: SRC };
    const { historique } = await go('cafe pastille', { ...a, valeur: 'oui' });
    expect((await cafe()).tags).toEqual(['chiens']);
    expect(await go('cafe pastille', { ...a, valeur: 'oui' })).toMatchObject({ inchange: true });
    await undo(historique!);
    expect((await cafe()).tags).toEqual([]);
    expect(await db.select().from(s.fieldSources)).toHaveLength(0);
    await no('cafe pastille', { ...a, pastille: 'toString', valeur: 'oui' }, /inconnue/);
    await no('cafe pastille', { ...a, valeur: 'true' }, /oui/);
  });
  it('enseigne : regrouper, renommer pour toutes, quitter sans toucher aux autres', async () => {
    await no('cafe enseigne', { cafe: 'cafe-1', enseigne: 'chaine' }, /--nom/);
    await go('cafe enseigne', { cafe: 'cafe-1', enseigne: 'chaine', nom: 'Chaîne' });
    await go('cafe enseigne', { cafe: 'cafe-2', enseigne: 'chaine' });
    expect([...(await groupsOf(db)).keys()].sort()).toEqual(['k1', 'k2']);
    expect((await sim('cafe enseigne', { cafe: 'cafe-3', enseigne: 'chaine', nom: 'Autre' })).avertissements.join()).toMatch(/cafe-1, cafe-2/);
    const { historique } = await go('cafe enseigne', { cafe: 'cafe-1', retirer: 'oui' });
    expect(await db.select().from(s.cafeGroupMembers)).toMatchObject([{ cafeId: 'k2' }]);
    await undo(historique!);
    expect(await db.select().from(s.cafeGroupMembers)).toHaveLength(2);
  });
});

// Le parcours complet que les anciennes commandes n'avaient pas (issue 99).
describe('chaque opération à confirmer', () => {
  const CASES: [string, Args, Args][] = [
    ['cafe institution', { valeur: 'oui', raison: 'Depuis 1950' }, { valeur: 'oui', raison: 'Autre' }], ['cafe chouchou', { valeur: 'non', raison: 'Inadapté' }, { valeur: 'non', raison: 'Autre' }],
    ['cafe enseigne', { enseigne: 'chaine', nom: 'Chaîne' }, { enseigne: 'chaine', nom: 'Autre' }], ['cafe google', { place: 'ChIJ_candidate_1' }, { place: 'ChIJ_candidate_2' }],
    ['cafe quartier', { quartier: 'Neuf', nouveau: 'oui' }, { quartier: 'Vieux', nouveau: 'oui' }],
  ];
  it.each(CASES)('%s : sans code rien, code d’une autre demande ou déjà servi refusé, une seule écriture, annulable', async (name, args, other) => {
    const a = { cafe: 'cafe-1', ...args }, was = JSON.stringify([{ ...await cafe(), updatedAt: 0 }, await db.select().from(s.cafeGroupMembers), await db.select().from(s.placeLinks)]);
    const { code } = await sim(name, a), run = (x: Args, c?: string) => execute(db, op(name), x, { channel: 'mac', code: c });
    await expect(run(a)).rejects.toThrow(/sensible/);
    await expect(run({ cafe: 'cafe-1', ...other }, code)).rejects.toThrow(/ne correspond pas/);
    expect(await logs()).toHaveLength(0);
    const { historique } = await run(a, code);
    expect(await logs()).toHaveLength(1);
    await undo(historique!);
    await expect(run(a, code)).rejects.toThrow(/déjà servi/);
    expect(JSON.stringify([{ ...await cafe(), updatedAt: 0 }, await db.select().from(s.cafeGroupMembers), await db.select().from(s.placeLinks)])).toBe(was);
  });
  it('une fiche tenue par son gérant rend tout sensible', async () => {
    await manager();
    expect(await sim('cafe pastille', { cafe: 'cafe-1', pastille: 'chiens', valeur: 'oui', source: SRC })).toMatchObject({ sensible: true, avertissements: [expect.stringMatching(/gérant/)] });
    expect(await sim('cafe horaires', { cafe: 'cafe-1', jours: WEEK, source: SRC })).toMatchObject({ sensible: true });
  });
});

describe('lecture et copie locale', () => {
  const read = (name: string, args: Args) => LECTURES.find((l) => l.name === name)!.read(db, args, new Date());
  it('chercher liste toutes les fiches possibles ; voir signale ce qui manque et ce qui est vieux, sans nom de membre', async () => {
    expect(await read('cafe chercher', { q: 'café' })).toMatchObject({ trouves: 3 });
    expect(await read('cafe chercher', { q: 'cafe 2' })).toMatchObject({ trouves: 1, cafes: [{ slug: 'cafe-2' }] });
    await db.insert(s.openingHours).values({ cafeId: 'k1', weekday: 0, opens: '08:00', closes: '18:00', source: SRC, verifiedAt: new Date(Date.now() - 100 * 86_400_000) });
    await db.insert(s.cafeMedia).values({ id: 'm', cafeId: 'k1', r2Key: 'cafes/k1/1.webp', sourceUrl: SRC, author: 'Ana Secret', platform: 'membre', retrievedAt: new Date() });
    const seen = JSON.stringify(await read('cafe voir', { cafe: 'cafe-1' }));
    expect(seen).toContain('il y a 100 jours'); expect(seen).toContain('Aucun texte'); expect(seen).not.toContain('Ana Secret');
  });
  it('la copie ne contient que des tables du guide, et jamais une colonne qui nomme quelqu’un', async () => {
    expect(Object.keys(COPIE)).toEqual(['countries', 'cities', 'cafes', 'opening_hours', 'opening_exceptions', 'field_sources', 'cafe_media', 'cafe_groups', 'cafe_group_members', 'collections', 'collection_items']);
    const cols = Object.values(COPIE).flatMap((t) => t.colonnes);
    for (const c of ['created_by', 'note', 'user_id', 'email', 'institution_reason']) expect(cols).not.toContain(c);
    await db.insert(s.cafeMedia).values({ id: 'm', cafeId: 'k1', r2Key: 'cafes/k1/1.webp', sourceUrl: SRC, author: 'Ana Secret', platform: 'membre', retrievedAt: new Date() });
    // Vers elle-même : la requête est la vraie, et relancer ne double rien.
    expect(await copier(db.$client, db.$client)).toMatchObject({ cafes: 3, collection_items: 3, cafe_media: 1 });
    expect(await db.select().from(s.cafes)).toHaveLength(3);
    expect((await db.select().from(s.cafeMedia))[0].author).toBe('Un membre du guide');
  });
});
