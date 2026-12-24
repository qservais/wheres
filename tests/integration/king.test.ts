import { eq } from 'drizzle-orm';
import { beforeEach, describe, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { deleteAccount } from '../../src/domain/account';
import { evaluateBadges } from '../../src/domain/badges';
import { cafeKing, closeKingWeeks, closeWeek, crownBadges, crownCounts, kingBoards, myKing } from '../../src/domain/king';
import { leaderboard } from '../../src/domain/leaderboard';
import { addDays, evaluateSecrets } from '../../src/domain/secret-stickers';
import { balance } from '../../src/domain/woffees';
import { CROWN_IDS } from '../../src/lib/stickers';
import { env } from 'cloudflare:workers';
import { seedUser, seedWorld } from '../helpers/fixtures';

const W = '2027-01-04'; // un lundi, heure d'hiver (UTC+1)
let db: Db, n: number;
/** Visite confirmée à cette heure du serveur (UTC). `on` : jour écrit sur la visite. */
const stamp = (userId: string, cafeId: string, at: string, on = at.slice(0, 10)) =>
  db.insert(s.visits).values({ id: `v${String(++n).padStart(4, '0')}`, userId, cafeId, visitedOn: on, confirmation: 'confirmed', createdAt: new Date(at), confirmedAt: new Date(at) });
/** `days` jours de suite à midi, depuis le lundi de la semaine. */
const play = async (userId: string, cafeId: string, week: string, days: number, hour = '11') => { for (let d = 0; d < days; d++) await stamp(userId, cafeId, `${addDays(week, d)}T${hour}:00:00Z`); };
const after = (week: string) => new Date(`${addDays(week, 7)}T03:30:00Z`); // le cron du lundi
const crowns = () => db.select().from(s.counterCrowns).orderBy(s.counterCrowns.week, s.counterCrowns.cafeId);
const stickers = async (u: string) => (await db.select({ id: s.userBadges.badgeId }).from(s.userBadges).where(eq(s.userBadges.userId, u))).map((r) => r.id).sort();

beforeEach(async () => {
  n = 0;
  db = await seedWorld(4);
  await db.batch([db.delete(s.user), db.delete(s.crownWeeks)]);
  for (const id of ['ana', 'bob', 'cleo']) { await seedUser(db, id); await db.update(s.user).set({ handle: id, profilePublic: true }).where(eq(s.user.id, id)); }
});

describe('points de la semaine', () => {
  it('doublons : plusieurs visites confirmées le même jour civil ne font qu’un point', async () => {
    await stamp('ana', 'k1', `${W}T08:00:00Z`);
    await stamp('ana', 'k1', `${W}T17:00:00Z`, '2027-01-03');
    expect((await kingBoards(db, W)).get('k1')).toMatchObject([{ userId: 'ana', points: 1 }]);
  });
  it('une visite déclarée, ou confirmée sans heure de serveur, ne compte pas', async () => {
    await db.insert(s.visits).values([
      { id: 'd1', userId: 'ana', cafeId: 'k1', visitedOn: W, confirmation: 'declared', createdAt: new Date(`${W}T09:00:00Z`) },
      { id: 'd2', userId: 'ana', cafeId: 'k1', visitedOn: addDays(W, 1), confirmation: 'confirmed', createdAt: new Date(`${W}T09:00:00Z`) },
    ]);
    expect((await kingBoards(db, W)).size).toBe(0);
  });
  it('bornes : lundi 00 h compris, lundi suivant exclu, à l’heure de Bruxelles', async () => {
    await stamp('ana', 'k1', '2027-01-03T22:59:59Z', '2027-01-03'); // dimanche 23:59:59
    await stamp('ana', 'k1', '2027-01-03T23:00:00Z', '2027-01-04'); // lundi 00:00
    await stamp('ana', 'k1', '2027-01-10T22:59:59Z', '2027-01-10'); // dimanche suivant 23:59:59
    await stamp('ana', 'k1', '2027-01-10T23:00:00Z', '2027-01-11'); // lundi suivant 00:00
    expect((await kingBoards(db, W)).get('k1')![0].days).toEqual(['2027-01-04', '2027-01-10']);
  });
  it.each([
    ['printemps', '2027-03-22', '2027-03-21T23:00:00Z', '2027-03-28T21:59:59Z', '2027-03-28T22:00:00Z'], // 167 heures
    ['automne', '2027-10-25', '2027-10-24T22:00:00Z', '2027-10-31T22:59:59Z', '2027-10-31T23:00:00Z'], // 169 heures
  ])('changement d’heure (%s)', async (_, week, first, last, next) => {
    await stamp('ana', 'k1', first, week); await stamp('ana', 'k1', last, addDays(week, 6)); await stamp('ana', 'k1', next, addDays(week, 7));
    expect((await kingBoards(db, week)).get('k1')![0].days).toEqual([week, addDays(week, 6)]);
    await expect(closeWeek(db, week, new Date(+new Date(next) - 1))).rejects.toThrow('non clôturable');
    expect(await closeWeek(db, week, new Date(next))).toMatchObject({ crowns: 1 });
  });
});

describe('clôture', () => {
  it('égalité : le premier à atteindre le total gagne, puis l’identifiant', async () => {
    await play('bob', 'k1', W, 2, '10'); await play('ana', 'k1', W, 2, '11'); // bob atteint 2 une heure plus tôt
    await play('cleo', 'k2', W, 2); await play('bob', 'k2', W, 2); // même instant
    await closeWeek(db, W, after(W));
    expect((await crowns()).map((c) => [c.cafeId, c.userId])).toEqual([['k1', 'bob'], ['k2', 'bob']]);
  });
  it('sous deux jours, et semaine vide : aucun vainqueur, la semaine est close quand même', async () => {
    await play('ana', 'k1', W, 1);
    expect(await closeKingWeeks(db, W, after(addDays(W, 7)))).toEqual([W, addDays(W, 7)]);
    expect(await crowns()).toEqual([]);
  });
  it('deux adresses d’une même enseigne : deux compétitions', async () => {
    const [{ cityId }] = await db.select({ cityId: s.cafes.cityId }).from(s.cafes).where(eq(s.cafes.id, 'k1'));
    await db.insert(s.cafeGroups).values({ id: 'g', cityId, slug: 'maison', name: 'Maison', createdAt: new Date() });
    await db.insert(s.cafeGroupMembers).values([{ cafeId: 'k1', groupId: 'g' }, { cafeId: 'k2', groupId: 'g' }]);
    await play('ana', 'k1', W, 2); await play('bob', 'k2', W, 3);
    await closeWeek(db, W, after(W));
    expect((await crowns()).map((c) => [c.cafeId, c.userId, c.points])).toEqual([['k1', 'ana', 2], ['k2', 'bob', 3]]);
  });
  it('relance, même simultanée : rien en double, rien de recalculé', async () => {
    await play('ana', 'k1', W, 3); await play('bob', 'k1', W, 2);
    await Promise.all([closeKingWeeks(db, W, after(W)), closeKingWeeks(db, W, after(W))]);
    const first = await crowns();
    await db.delete(s.visits).where(eq(s.visits.userId, 'ana')); // supprimer ses visites après coup ne réélit personne
    expect(await closeKingWeeks(db, W, after(W))).toEqual([]);
    expect(await closeWeek(db, W, after(W))).toBeNull();
    expect(await crowns()).toEqual(first);
    expect(await stickers('ana')).toEqual(['king-du-comptoir']);
  });
  it('compte supprimé : ses couronnes partent avec lui, le deuxième n’en hérite pas', async () => {
    await play('ana', 'k1', W, 3); await play('bob', 'k1', W, 2);
    await closeWeek(db, W, after(W));
    await deleteAccount(db, env.MEDIA, 'ana');
    await closeKingWeeks(db, W, after(W));
    expect(await crowns()).toEqual([]);
  });
  it('des nuits ratées se rattrapent dans l’ordre', async () => {
    const weeks = [0, 7, 14].map((d) => addDays(W, d));
    for (const w of weeks) await play('ana', 'k1', w, 2);
    expect(await closeKingWeeks(db, W, after(weeks[2]))).toEqual(weeks);
    expect(await stickers('ana')).toEqual(['encore-moi', 'king-du-comptoir']);
  });
  it('éteint (drapeau vide) : rien n’est clos', async () => {
    await play('ana', 'k1', W, 3);
    expect(await closeKingWeeks(db, '', after(W))).toEqual([]);
    expect(await db.select().from(s.crownWeeks)).toEqual([]);
  });
  it('un membre discret joue sans pouvoir gagner ; un membre du classement à profil privé, oui', async () => {
    await db.update(s.user).set({ profilePublic: false }).where(eq(s.user.id, 'ana'));
    await db.update(s.user).set({ profilePublic: false, rankingOptIn: true }).where(eq(s.user.id, 'bob'));
    await play('ana', 'k1', W, 4); await play('bob', 'k1', W, 2);
    await closeWeek(db, W, after(W));
    expect((await crowns()).map((c) => c.userId)).toEqual(['bob']);
  });
});

describe('stickers permanents', () => {
  it('gains simultanés : trois adresses la même semaine, deux stickers, aucun woffee, aucun secret, classement inchangé', async () => {
    for (const k of ['k1', 'k2', 'k3']) await play('ana', k, W, 2);
    await evaluateBadges(db, 'ana', after(W)); await evaluateSecrets(db, 'ana', after(W));
    const before = [await balance(db, 'ana'), await leaderboard(db), await db.select().from(s.secretStickers), await stickers('ana')] as const;
    expect(await closeWeek(db, W, after(W))).toEqual({ crowns: 3, stickers: 2 });
    await evaluateBadges(db, 'ana', after(W)); await evaluateSecrets(db, 'ana', after(W));
    expect([await balance(db, 'ana'), await leaderboard(db), await db.select().from(s.secretStickers)]).toEqual(before.slice(0, 3));
    expect(await stickers('ana')).toEqual([...before[3], 'king-du-comptoir', 'tournee-royale'].sort());
  });
  it('les seuils : suite, hors série, adresses, total', () => {
    const at = (cafeId: string, ...i: number[]) => i.map((k) => ({ cafeId, week: addDays(W, 7 * k) }));
    const got = (won: { cafeId: string; week: string }[]) => { const p = crownBadges(crownCounts(won)).progress; return CROWN_IDS.filter((id) => p[id].current === p[id].target); };
    expect(got([])).toEqual([]);
    expect(got([...at('a', 0), ...at('b', 1)])).toEqual(['king-du-comptoir']); // deux semaines de suite, mais pas la même adresse
    expect(got(at('a', 0, 2, 4, 6))).toEqual(['king-du-comptoir', 'comme-a-la-maison']);
    expect(got(at('a', 0, 1, 2, 3))).toEqual(['king-du-comptoir', 'encore-moi', 'comme-a-la-maison']);
    expect(got(at('a', 0, 1, 2, 3, 4))).toContain('intouchable');
    expect(got([...at('a', 0, 2, 4), ...at('b', 0, 2, 4), ...at('c', 0, 2, 4, 6)])).toEqual(['king-du-comptoir', 'comme-a-la-maison', 'tournee-royale', 'legende-locale']);
  });
  it('la progression d’une série interrompue repart de zéro', () => {
    const won = [0, 1, 2].map((i) => ({ cafeId: 'a', week: addDays(W, 7 * i) }));
    expect(crownCounts(won, addDays(W, 14)).intouchable).toBe(3);
    expect(crownCounts(won, addDays(W, 21)).intouchable).toBe(0);
  });
});

describe('affichage', () => {
  const next = addDays(W, 7), now = new Date(`${addDays(next, 1)}T12:00:00Z`); // mardi de la semaine suivante
  it('titre en cours et résultats provisoires séparés, sans date ni identifiant', async () => {
    await play('ana', 'k1', W, 3); await play('bob', 'k1', next, 2);
    expect(await cafeKing(db, 'k1', { from: W, now })).toMatchObject({ title: null, pending: true }); // avant la clôture
    await closeWeek(db, W, after(W));
    const k = await cafeKing(db, 'k1', { from: W, now });
    expect(k).toEqual({ title: { handle: 'ana', public: true, points: 3, mine: false }, pending: false, rows: [{ rank: 1, handle: 'bob', points: 2, public: true }], me: null });
    expect(JSON.stringify(k)).not.toMatch(/\d{4}-\d{2}|\d{10}|userId/);
  });
  it('un vainqueur redevenu discret garde son titre sans son pseudo', async () => {
    await play('ana', 'k1', W, 2);
    await closeWeek(db, W, after(W));
    await db.update(s.user).set({ profilePublic: false }).where(eq(s.user.id, 'ana'));
    expect((await cafeKing(db, 'k1', { from: W, now })).title).toEqual({ handle: null, public: false, points: 2, mine: false });
  });
  it('le titre ne dure qu’une semaine', async () => {
    await play('ana', 'k1', W, 2);
    await closeWeek(db, W, after(W)); await closeWeek(db, next, after(next));
    expect((await cafeKing(db, 'k1', { from: W, now: new Date(+now + 7 * 864e5) })).title).toBeNull();
  });
  it('ce qu’il me manque, et quand c’est trop tard', async () => {
    await play('bob', 'k1', next, 2); await stamp('ana', 'k1', `${next}T10:00:00Z`);
    expect((await cafeKing(db, 'k1', { from: W, userId: 'ana', now })).me).toEqual({ points: 1, rank: 2, need: 2, late: false, listed: true });
    const sunday = new Date(`${addDays(next, 6)}T12:00:00Z`);
    expect((await cafeKing(db, 'k1', { from: W, userId: 'ana', now: sunday })).me).toMatchObject({ need: 2, late: true });
    expect((await cafeKing(db, 'k1', { from: W, userId: 'cleo', now })).me).toMatchObject({ points: 0, rank: null, need: 3 });
  });
  it('passeport : victoires, titres et courses', async () => {
    await play('ana', 'k1', W, 2); await stamp('ana', 'k2', `${next}T10:00:00Z`);
    await closeWeek(db, W, after(W));
    expect(await myKing(db, 'ana', now)).toMatchObject({
      wins: 1, titles: [{ name: 'Café 1', path: 'belgique/liege/cafe-1/', points: 2 }], races: [{ name: 'Café 2', points: 1, rank: 1, need: 1, late: false }],
    });
  });
});
