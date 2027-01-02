import { reset } from 'cloudflare:test';
import { eq } from 'drizzle-orm';
import { beforeEach, describe, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { attribuer, manquants, notificationVoir, queteVoir, stickerVoir, villeVoir } from '../../src/domain/ops/progression';
import { SECRET_STICKERS } from '../../src/secret/scc/catalog';
import { NOW, seedUser, seedWorld } from '../helpers/fixtures';

const T = new Date('2026-12-21T10:00:00Z'); // lundi, 11 h à Bruxelles
let db: Db;
// La visite est posée sans passer par le site : le sticker est dû, pas encore attribué.
const visit = (id: string, userId: string, cafeId: string) => db.insert(s.visits).values({ id, userId, cafeId, visitedOn: '2026-12-19', confirmation: 'declared', createdAt: NOW } as typeof s.visits.$inferInsert);
beforeEach(async () => { await reset(); db = await seedWorld(6); await seedUser(db, 'secret-id'); });

describe('stickers et progression', () => {
  it('explique une règle publique, sans rien écrire ; un sticker secret n’existe pas ici', async () => {
    const all = await stickerVoir(db, {}, T);
    expect(all.stickers.find((x) => x.id === 'first-sip')).toMatchObject({ cible: 1, atteignable: true });
    expect(all.stickers.find((x) => x.id === 'three-cities')?.atteignable).toBe(false);
    const text = JSON.stringify(all);
    for (const x of Object.values(SECRET_STICKERS)) expect(text).not.toContain(x.name);
    for (const id of Object.keys(SECRET_STICKERS)) { expect(text).not.toContain(`"${id}"`); await expect(stickerVoir(db, { sticker: id }, T)).rejects.toThrow(/secret/); }
    expect(await db.$count(s.userBadges)).toBe(0);
  });
  it('un sticker dû se voit, s’attribue une fois avec ses woffees, et ne nomme personne', async () => {
    await visit('v1', 'secret-id', 'k1');
    const seen = await stickerVoir(db, { sticker: 'first-sip', membre: 'SECRET-ID@example.com' }, T);
    expect(seen.stickers).toMatchObject([{ avancement: '1/1', obtenu: false, aAttribuer: true }]);
    const { bilan } = await manquants(db, undefined, T);
    expect(bilan.stickers).toMatchObject({ 'first-sip': 1 });
    expect(await db.$count(s.userBadges)).toBe(0);
    const done = await attribuer(db, undefined, T);
    expect(done.stickers).toEqual(bilan.stickers);
    expect(done.woffees).toBe(bilan.woffees);
    expect(JSON.stringify([seen, bilan, done, await db.select().from(s.auditLog)])).not.toMatch(/secret-id/i);
    expect((await attribuer(db, undefined, T)).membresConcernes).toBe(0);
    expect(await db.$count(s.auditLog, eq(s.auditLog.action, 'stickers.award_due'))).toBe(1);
  });
  it('à totaux égaux, un autre membre concerné change le bilan : le code montré ne vaut plus', async () => {
    await seedUser(db, 'autre');
    await visit('v1', 'secret-id', 'k1');
    const avant = (await manquants(db, undefined, T)).bilan;
    expect((await manquants(db, undefined, T)).bilan).toEqual(avant);
    await attribuer(db, 'secret-id', T);
    await visit('v2', 'autre', 'k1');
    const apres = (await manquants(db, undefined, T)).bilan;
    expect(apres.stickers).toEqual(avant.stickers);
    expect(apres.empreinte).not.toBe(avant.empreinte);
  });
  it('membre inconnu ou vide : refusé, jamais « tout le monde »', async () => {
    await expect(manquants(db, '', T)).rejects.toThrow(/Aucun compte/);
    await expect(attribuer(db, 'personne', T)).rejects.toThrow(/Aucun compte/);
  });
  it('quartiers d’une ville : un sticker à partir de deux cafés', async () => {
    for (const [k, q] of [['k1', 'Outremeuse'], ['k2', 'Outremeuse'], ['k3', 'Centre']]) await db.update(s.cafes).set({ quartier: q }).where(eq(s.cafes.id, k));
    const v = await villeVoir(db, { ville: 'liege' }, T);
    expect(v.quartiers).toMatchObject([{ id: 'quartier:liege:outremeuse', sticker: true, dessin: true }, { id: 'quartier:liege:centre', sticker: false }]);
    expect(v.sansQuartier).toHaveLength(3);
    await expect(villeVoir(db, { ville: 'atlantide' }, T)).rejects.toThrow(/inconnue/);
  });
  it('quête : celle d’un nouveau passeport, ou d’un membre', async () => {
    expect((await queteVoir(db, {}, T)).quete?.texte).toMatch(/jamais allé/);
    expect((await queteVoir(db, { membre: 'secret-id' }, T)).quete).toMatchObject({ reussie: false });
  });
});

describe('notification de proximité : pourquoi un café se tairait', () => {
  const hours = (weekday: number, opens = '08:00', closes = '18:00') => db.insert(s.openingHours).values({ cafeId: 'k1', weekday, opens, closes, source: 'x', verifiedAt: T });
  const voir = (at: Date) => notificationVoir(db, { cafe: 'cafe-1' }, at);
  it('sans horaire, fermé, en pause, ou surveillé', async () => {
    expect((await voir(T)).muet.join()).toMatch(/aucun horaire/);
    await hours(3); // jeudi
    expect((await voir(T)).muet.join()).toMatch(/fermé en ce moment/);
    await hours(0);
    expect(await voir(T)).toMatchObject({ surveillable: true, muet: [], lien: '/fr/belgique/liege/cafe-1/' });
    await db.update(s.cafes).set({ status: 'temp_closed' }).where(eq(s.cafes.id, 'k1'));
    expect((await voir(T)).surveillable).toBe(false);
  });
  it('férié sans annonce : l’app écarte le café ce jour-là ; une date enregistrée fait foi (#144)', async () => {
    await hours(4); // vendredi 25 décembre 2026
    const noel = new Date('2026-12-25T10:00:00Z');
    expect(await voir(noel)).toMatchObject({ surveillable: false, attention: expect.stringContaining('férié'), datesParticulieres: [] });
    await db.insert(s.openingExceptions).values({ id: 'e', cafeId: 'k1', date: '2026-12-25', closed: false, opens: '10:00', closes: '16:00', source: 'x', status: 'approved' });
    const annonce = await voir(noel);
    expect(annonce).toMatchObject({ surveillable: true, datesParticulieres: ['2026-12-25'] });
    expect(annonce).not.toHaveProperty('attention');
    await db.update(s.openingExceptions).set({ closed: true, opens: null, closes: null });
    expect((await voir(noel)).surveillable).toBe(false);
  });
  it('ouvert le lendemain d’un férié : ni surveillé ni dit ouvert le jour même', async () => {
    await hours(4);
    await hours(5); // samedi 26
    expect(await voir(new Date('2026-12-25T10:00:00Z'))).toMatchObject({ surveillable: false, statut: 'Horaires à confirmer', attention: expect.stringContaining('férié') });
  });
  it('même réponse que l’iPhone : ouvert maintenant et encore dans une heure (RT-42-02)', async () => {
    await hours(0, '13:00', '18:00');
    const a = async (h: string) => (await voir(new Date(`2026-12-21T${h}:00Z`))).surveillable; // une heure de moins qu'à Bruxelles
    expect([await a('08:30'), await a('11:30'), await a('12:00'), await a('15:50'), await a('16:10'), await a('19:00')]).toEqual([false, false, true, true, false, false]);
  });
  it('autour d’un férié, nuit comprise', async () => {
    await hours(4, '14:00');
    expect((await voir(new Date('2026-12-24T09:00:00Z'))).surveillable).toBe(false); // 10 h : il n'ouvre que le lendemain
    expect((await voir(new Date('2026-12-25T19:00:00Z'))).surveillable).toBe(false); // déjà fermé, samedi aussi
    await db.update(s.openingHours).set({ opens: '18:00', closes: '02:00' }).where(eq(s.openingHours.cafeId, 'k1'));
    expect(await voir(new Date('2026-12-25T23:30:00Z'))).toMatchObject({ surveillable: false, attention: expect.stringContaining('férié') }); // 0 h 30 : le créneau du férié n'est pas établi, sa nuit non plus
    expect(await voir(new Date('2026-12-24T16:00:00Z'))).toMatchObject({ surveillable: false, attention: expect.stringContaining('férié') }); // la veille, 17 h : l'ouverture de 18 h le lendemain ne compte pas
    await db.insert(s.openingExceptions).values({ id: 'n', cafeId: 'k1', date: '2026-12-25', closed: false, opens: '18:00', closes: '02:00', source: 'x', status: 'approved' });
    expect((await voir(new Date('2026-12-25T23:30:00Z'))).surveillable).toBe(true); // annoncé : encore ouvert de la veille
  });
});
