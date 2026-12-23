import { env } from 'cloudflare:workers';
import { beforeEach, describe, expect, it } from 'vitest';
import { eq } from 'drizzle-orm';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { evaluateBadges } from '../../src/domain/badges';
import { addVisit, deleteVisit } from '../../src/domain/collection';
import { leaderboard, monthStart, ProfileError, publicProfile, rankOf, updateProfile, validateHandle } from '../../src/domain/leaderboard';
import { anonVoter, toggleLike } from '../../src/domain/likes';
import { activeOffers, redeem, ShopError, validateCode } from '../../src/domain/shop';
import { balance, WOFFEE_RULES } from '../../src/domain/woffees';
import { GET as getLikes, POST as postLike } from '../../src/pages/api/likes';
import { POST as postProfile } from '../../src/pages/api/profile';
import { POST as postVisit } from '../../src/pages/api/visits';
import { POST as deleteVisitRoute } from '../../src/pages/api/visits/[id]/delete';
import { createOffer, OpsError } from '../../scripts/ops/ops';
import { apiCtx, LIEGE, NOW, seedUser, seedWorld } from '../helpers/fixtures';

const at = (i: number) => ({ lat: LIEGE.lat + i * 0.001, lon: LIEGE.lon, accuracy: 10 }); // sur place au café k{i}
const R = WOFFEE_RULES;

let db: Db;
beforeEach(async () => {
  db = await seedWorld(6);
  // Le stockage D1 est partagé entre les tests du fichier : on repart de zéro (cascade sur visites, journal, échanges…).
  await db.batch([db.delete(s.user), db.delete(s.cafeLikes), db.delete(s.offers)]);
  for (const id of ['u1', 'u2', 'u3']) await seedUser(db, id);
});

describe('woffees des visites', () => {
  it('première visite confirmée +30, autre jour +10, déclarée +5', async () => {
    expect((await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01', position: at(1) })).woffees).toBe(R.firstConfirmedVisit);
    expect((await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-02', position: at(1) })).woffees).toBe(R.repeatConfirmedVisit);
    expect((await addVisit(db, 'u1', { cafeId: 'k2', visitedOn: '2026-12-02' })).woffees).toBe(R.declaredVisit);
    expect(await balance(db, 'u1')).toBe(45);
  });

  it('pas de double gain le même jour ; une déclarée confirmée ensuite reçoit la différence', async () => {
    await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01' });
    expect((await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01' })).woffees).toBe(0);
    expect((await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01', position: at(1) })).woffees).toBe(25);
    expect((await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01', position: at(1) })).woffees).toBe(0);
    expect(await balance(db, 'u1')).toBe(R.firstConfirmedVisit);
    expect(await db.select().from(s.visits)).toHaveLength(1);
  });

  it('deux enregistrements simultanés le même jour : une seule visite, un seul gain', async () => {
    await Promise.all([1, 2, 3].map(() => addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01' })));
    expect(await db.select().from(s.visits)).toHaveLength(1);
    expect(await balance(db, 'u1')).toBe(R.declaredVisit);
  });

  it('la suppression d’une visite annule ses woffees par une écriture inverse', async () => {
    const v = await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01', position: at(1) });
    await deleteVisit(db, 'u1', v.id);
    expect(await balance(db, 'u1')).toBe(0);
    const rows = await db.select().from(s.woffeeLedger).where(eq(s.woffeeLedger.ref, v.id));
    expect(rows.map((r) => [r.reason, r.amount])).toEqual([['visit', 30], ['visit_reversal', -30]]);
  });

  it('un badge rapporte +50 une seule fois', async () => {
    await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01' });
    expect((await evaluateBadges(db, 'u1')).woffees).toBe(R.badge); // first-sip
    expect((await evaluateBadges(db, 'u1')).woffees).toBe(0);
    expect(await balance(db, 'u1')).toBe(R.declaredVisit + R.badge);
  });

  it('API : la réponse dit les woffees gagnés et si la visite compte au classement ; suppression par la route', async () => {
    const fd = new FormData();
    fd.set('cafeId', 'k1');
    fd.set('visitedOn', '2026-12-01');
    const user = await seedUser(db, 'u1');
    const res = await postVisit(apiCtx(new Request('https://wheres.coffee/api/visits/', { method: 'POST', body: fd, headers: { accept: 'application/json' } }), user));
    const body = await res.json() as { woffees: number; confirmed: boolean; visit: { id: string } };
    expect(body).toMatchObject({ woffees: R.declaredVisit + R.badge, confirmed: false });

    const del = (u: unknown) => deleteVisitRoute(apiCtx(new Request(`https://wheres.coffee/api/visits/${body.visit.id}/delete/`, { method: 'POST', headers: { accept: 'application/json' } }), u, { id: body.visit.id }));
    expect((await del(await seedUser(db, 'u2'))).status).toBe(404); // pas la sienne
    expect(await (await del(user)).json()).toEqual({ balance: R.badge }); // le badge reste acquis
  });
});

describe('likes', () => {
  const likeReq = (cafeId: string, cookie?: string) => {
    const fd = new FormData();
    fd.set('cafeId', cafeId);
    return new Request('https://wheres.coffee/api/likes/', { method: 'POST', body: fd, headers: cookie ? { cookie } : {} });
  };

  it('membre : interrupteur sur u:<id>', async () => {
    expect(await toggleLike(db, 'k1', 'u:u1')).toEqual({ liked: true, count: 1 });
    expect(await toggleLike(db, 'k1', 'u:u2')).toEqual({ liked: true, count: 2 });
    expect(await toggleLike(db, 'k1', 'u:u1')).toEqual({ liked: false, count: 1 });
  });

  it('anonyme : cookie posé au premier clic seulement, votant haché et salé, interrupteur', async () => {
    const first = await postLike(apiCtx(likeReq('k1'), null));
    expect(await first.json()).toEqual({ liked: true, count: 1 });
    const cookie = first.headers.get('set-cookie')!;
    expect(cookie).toMatch(/^wc_like=[0-9a-f-]{36}; Max-Age=31536000; Path=\/; HttpOnly; Secure; SameSite=Lax$/);
    const id = cookie.split(';')[0].split('=')[1];
    const [row] = await db.select().from(s.cafeLikes);
    expect(row.voter).toBe(await anonVoter(id, 'test-like-salt'));
    expect(row.voter).not.toContain(id);

    const second = await postLike(apiCtx(likeReq('k1', `wc_like=${id}`), null));
    expect(second.headers.get('set-cookie')).toBeNull();
    expect(await second.json()).toEqual({ liked: false, count: 0 });

    const counts = await getLikes(apiCtx(new Request(`https://wheres.coffee/api/likes/?ids=k1,k2`, { headers: { cookie: `wc_like=${id}` } }), null));
    expect(await counts.json()).toEqual({ counts: { k1: 0, k2: 0 }, liked: [] });
  });

  it('GET des compteurs et des likes du membre ; café inconnu → 404', async () => {
    await toggleLike(db, 'k2', 'u:u1');
    await toggleLike(db, 'k2', 'a:x');
    const res = await getLikes(apiCtx(new Request('https://wheres.coffee/api/likes/?ids=k1,k2'), { id: 'u1' }));
    expect(await res.json()).toEqual({ counts: { k1: 0, k2: 2 }, liked: ['k2'] });
    expect((await postLike(apiCtx(likeReq('nope'), { id: 'u1' }))).status).toBe(404);
  });
});

describe('profil public et classement', () => {
  it('validation du pseudo', async () => {
    expect(validateHandle(' Marie-Liege ')).toBe('marie-liege');
    for (const bad of ['ab', 'a'.repeat(25), 'marie_l', 'élodie', 'admin', 'wheres']) expect(() => validateHandle(bad)).toThrow(ProfileError);
    await updateProfile(db, 'u1', { handle: 'marie' });
    await expect(updateProfile(db, 'u2', { handle: 'Marie' })).rejects.toMatchObject({ status: 409 });
    await expect(updateProfile(db, 'u2', { profilePublic: true })).rejects.toMatchObject({ status: 422 }); // public sans pseudo
  });

  it('formulaire profil : le champ caché « off » précède la case, la dernière valeur gagne', async () => {
    const send = async (...vals: string[]) => {
      const fd = new FormData(); fd.set('handle', 'marie'); fd.set('next', '/fr/profil/');
      for (const v of vals) fd.append('profilePublic', v);
      const res = await postProfile(apiCtx(new Request('https://wheres.coffee/api/profile/', { method: 'POST', body: fd }), { id: 'u1' }));
      expect(res.status).toBe(303);
      return (await db.select({ p: s.user.profilePublic }).from(s.user).where(eq(s.user.id, 'u1')).get())!.p;
    };
    expect(await send('off', 'on')).toBe(true);
    expect(await send('off')).toBe(false);
  });

  it('formulaire profil : la case classement est indépendante de la case profil public', async () => {
    const fd = new FormData(); fd.set('handle', 'marie'); fd.set('next', '/fr/profil/');
    fd.append('profilePublic', 'off'); fd.append('rankingOptIn', 'off'); fd.append('rankingOptIn', 'on');
    const res = await postProfile(apiCtx(new Request('https://wheres.coffee/api/profile/', { method: 'POST', body: fd }), { id: 'u1' }));
    expect(res.status).toBe(303);
    expect(await db.select({ p: s.user.profilePublic, r: s.user.rankingOptIn }).from(s.user).where(eq(s.user.id, 'u1')).get()).toEqual({ p: false, r: true });
  });

  it('publicProfile : null si privé', async () => {
    await updateProfile(db, 'u1', { handle: 'marie' });
    expect(await publicProfile(db, 'marie')).toBeNull();
    await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01', position: at(1) });
    await addVisit(db, 'u1', { cafeId: 'k2', visitedOn: '2026-12-01' });
    await updateProfile(db, 'u1', { profilePublic: true });
    expect(await publicProfile(db, 'marie')).toMatchObject({ handle: 'marie', confirmedCafes: 1, stamps: [{ name: 'Café 1', confirmed: true }, { name: 'Café 2', confirmed: false }] });
  });

  it('classement : public/privé × participe/ne participe pas ; cafés confirmés puis woffees ; rang « Toi » même hors classement', async () => {
    // u1 : public, participe, 2 confirmés. u2 : privé, participe, 1 confirmé + beaucoup de déclarées.
    // u3 : public, ne participe pas, 3 confirmés. u4 : privé, ne participe pas, 3 confirmés.
    await seedUser(db, 'u4');
    for (const i of [1, 2]) await addVisit(db, 'u1', { cafeId: `k${i}`, visitedOn: '2026-12-01', position: at(i) });
    await addVisit(db, 'u2', { cafeId: 'k1', visitedOn: '2026-12-01', position: at(1) });
    for (const i of [2, 3, 4, 5, 6]) await addVisit(db, 'u2', { cafeId: `k${i}`, visitedOn: '2026-12-01' });
    for (const u of ['u3', 'u4']) for (const i of [1, 2, 3]) await addVisit(db, u, { cafeId: `k${i}`, visitedOn: '2026-12-01', position: at(i) });
    await updateProfile(db, 'u1', { handle: 'une', profilePublic: true, rankingOptIn: true });
    await updateProfile(db, 'u2', { handle: 'deux', rankingOptIn: true });
    await updateProfile(db, 'u3', { handle: 'trois', profilePublic: true });
    await updateProfile(db, 'u4', { handle: 'quatre' });

    const rows = await leaderboard(db, { limit: 10 });
    expect(rows).toEqual([
      { rank: 1, handle: 'une', cafes: 2, woffees: 60, linked: true },
      { rank: 2, handle: 'deux', cafes: 1, woffees: 55, linked: false }, // profil privé : pas de lien
    ]);
    for (const r of rows) expect(Object.keys(r).sort()).toEqual(['cafes', 'handle', 'linked', 'rank', 'woffees']); // allowlist publique
    expect(await publicProfile(db, 'deux')).toBeNull(); // participer n'ouvre pas la page membre
    expect(await publicProfile(db, 'trois')).not.toBeNull();
    expect(await rankOf(db, 'u3')).toEqual({ rank: 1, cafes: 3, woffees: 90, profilePublic: true, rankingOptIn: false, next: null });
    expect(await rankOf(db, 'u4')).toEqual({ rank: 1, cafes: 3, woffees: 90, profilePublic: false, rankingOptIn: false, next: null });
    expect((await leaderboard(db, { cityId: 'lg' })).map((r) => r.handle)).toEqual(['une', 'deux']);
    expect(await leaderboard(db, { cityId: 'ailleurs' })).toEqual([]);

    // Retrait : disparaît aussitôt, profil public inchangé.
    expect(await updateProfile(db, 'u1', { rankingOptIn: false })).toEqual({ handle: 'une', profilePublic: true, rankingOptIn: false });
    expect((await leaderboard(db)).map((r) => r.handle)).toEqual(['deux']);
    expect((await rankOf(db, 'u2'))?.rank).toBe(1);
  });

  it('écart avec le participant juste devant : seuls les participants sont nommés ; passer devant ou rejoindre selon l’égalité', async () => {
    await seedUser(db, 'u4');
    // une : 3 cafés. deux : 1 café + 5 déclarées (55 W). trois : 3 cafés, hors classement. u4 (quatre) : 1 café (30 W).
    for (const i of [1, 2, 3]) await addVisit(db, 'u1', { cafeId: `k${i}`, visitedOn: '2026-12-01', position: at(i) });
    await addVisit(db, 'u2', { cafeId: 'k1', visitedOn: '2026-12-01', position: at(1) });
    for (const i of [2, 3, 4, 5, 6]) await addVisit(db, 'u2', { cafeId: `k${i}`, visitedOn: '2026-12-01' });
    for (const i of [1, 2, 3]) await addVisit(db, 'u3', { cafeId: `k${i}`, visitedOn: '2026-12-01', position: at(i) });
    await addVisit(db, 'u4', { cafeId: 'k1', visitedOn: '2026-12-01', position: at(1) });
    await updateProfile(db, 'u1', { handle: 'une', rankingOptIn: true });
    await updateProfile(db, 'u2', { handle: 'deux', rankingOptIn: true });
    await updateProfile(db, 'u3', { handle: 'trois', profilePublic: true }); // public mais hors classement : jamais nommé
    await updateProfile(db, 'u4', { handle: 'quatre', rankingOptIn: true });

    expect((await rankOf(db, 'u1'))?.next).toBeNull(); // personne devant ; trois (3 cafés, autant de woffees) ne participe pas
    // Autant de cafés, deux mène aux woffees : un café de plus suffit pour passer devant.
    expect(await rankOf(db, 'u4')).toMatchObject({ rank: 3, next: { handle: 'deux', cafes: 1, passes: true } });
    // Deux cafés d'écart et moins de woffees (55 contre 90) : deux cafés de plus la rejoignent, sans garantie de passer devant.
    expect(await rankOf(db, 'u2')).toMatchObject({ rank: 2, woffees: 55, next: { handle: 'une', cafes: 2, passes: false } });
    await db.insert(s.woffeeLedger).values({ id: 'bonus', userId: 'u2', amount: 35, reason: 'badge', ref: 'x', createdAt: NOW });
    expect((await rankOf(db, 'u2'))?.next).toEqual({ handle: 'une', cafes: 2, passes: true }); // 90 contre 90 : les cafés à venir feront la différence
    // Sans café confirmé : pas de rang, mais l'écart avec le dernier classé.
    await seedUser(db, 'u5');
    expect(await rankOf(db, 'u5')).toMatchObject({ rank: null, next: { handle: 'quatre', cafes: 1, passes: false } });
  });

  it('classement du mois : cafés confirmés et woffees gagnés depuis le 1er, heure de Bruxelles ; vide en début de mois', async () => {
    expect(monthStart(new Date('2026-12-22T10:00:00Z')).toISOString()).toBe('2026-11-30T23:00:00.000Z'); // hiver, UTC+1
    expect(monthStart(new Date('2026-06-30T22:30:00Z')).toISOString()).toBe('2026-06-30T22:00:00.000Z'); // déjà le 1er juillet à Bruxelles, UTC+2
    const since = monthStart(new Date('2026-12-22T10:00:00Z'));
    const visit = (id: string, userId: string, cafeId: string, visitedOn: string, confirmedAt: Date | null) =>
      db.insert(s.visits).values({ id, userId, cafeId, visitedOn, confirmation: 'confirmed', createdAt: NOW, confirmedAt });
    const gain = (id: string, userId: string, amount: number, reason: string, createdAt: Date) =>
      db.insert(s.woffeeLedger).values({ id, userId, amount, reason, ref: id, createdAt });
    const nov = new Date('2026-11-30T22:59:00Z'), dec = new Date('2026-11-30T23:00:00Z'); // 23 h 59 le 30 novembre, minuit le 1er décembre
    await updateProfile(db, 'u1', { handle: 'une', rankingOptIn: true });
    await updateProfile(db, 'u2', { handle: 'deux', rankingOptIn: true });
    // une : 3 cafés en novembre (dont un sans heure de confirmation), rien en décembre.
    await visit('a1', 'u1', 'k1', '2026-11-30', nov); await visit('a2', 'u1', 'k2', '2026-11-30', null); await visit('a3', 'u1', 'k3', '2026-11-12', null);
    await gain('g1', 'u1', 90, 'visit', nov);
    expect(await leaderboard(db, { since })).toEqual([]); // début de mois : état vide, pas de report du mois passé
    expect(await rankOf(db, 'u1', { since })).toMatchObject({ rank: null, cafes: 0, woffees: 0, next: null });
    // deux : 1 café en décembre dès minuit ; une revient dans un café déjà visité (il compte ce mois-ci) et en confirme un le 1er sans heure.
    await visit('b1', 'u2', 'k1', '2026-12-01', dec); await gain('g2', 'u2', 30, 'visit', dec);
    await visit('a4', 'u1', 'k1', '2026-12-05', new Date('2026-12-05T09:00:00Z')); await visit('a5', 'u1', 'k4', '2026-12-01', null);
    await gain('g3', 'u1', 40, 'visit', new Date('2026-12-05T09:00:00Z'));
    await gain('g4', 'u1', -200, 'sticker', new Date('2026-12-06T09:00:00Z')); // un achat en boutique ne retire rien au mois
    expect(await leaderboard(db, { since })).toEqual([
      { rank: 1, handle: 'une', cafes: 2, woffees: 40, linked: false },
      { rank: 2, handle: 'deux', cafes: 1, woffees: 30, linked: false },
    ]);
    expect(await rankOf(db, 'u2', { since })).toMatchObject({ rank: 2, cafes: 1, woffees: 30, next: { handle: 'une', cafes: 1, passes: false } });
    expect((await leaderboard(db))[0]).toMatchObject({ handle: 'une', cafes: 4, woffees: -70 }); // le classement global, lui, ne change pas de règle
  });

  it('classement : participer exige un pseudo, effacer le pseudo d’un participant est refusé', async () => {
    await expect(updateProfile(db, 'u1', { rankingOptIn: true })).rejects.toMatchObject({ status: 422 });
    await updateProfile(db, 'u1', { handle: 'une', rankingOptIn: true });
    await expect(updateProfile(db, 'u1', { handle: null })).rejects.toMatchObject({ status: 422 });
    expect((await db.select({ p: s.user.profilePublic }).from(s.user).where(eq(s.user.id, 'u1')).get())!.p).toBe(false); // aucun profil réactivé
  });
});

describe('boutique', () => {
  const give = (userId: string, amount: number) => db.insert(s.woffeeLedger).values({ id: crypto.randomUUID(), userId, amount, reason: 'test', ref: crypto.randomUUID(), createdAt: NOW });
  const offer = (stock = 5, cost = '40') => createOffer(db, { cafe: 'k1', title: 'Un cookie', cost, stock: String(stock) });

  it('échange : code lisible, stock − 1, écriture négative', async () => {
    const o = await offer();
    await give('u1', 100);
    const r = await redeem(db, 'u1', o.id);
    expect(r.code).toMatch(/^[A-HJ-NP-Z2-9]{4}-[A-HJ-NP-Z2-9]{4}$/);
    expect(r.balance).toBe(60);
    expect((await db.select().from(s.offers))[0].stock).toBe(4);
    expect((await activeOffers(db)).map((x) => x.id)).toEqual([o.id]);
  });

  it('solde insuffisant : rien n’est écrit', async () => {
    const o = await offer();
    await give('u1', 39);
    await expect(redeem(db, 'u1', o.id)).rejects.toMatchObject({ status: 422 });
    expect(await db.select().from(s.redemptions)).toHaveLength(0);
    expect((await db.select().from(s.offers))[0].stock).toBe(5);
    expect(await balance(db, 'u1')).toBe(39);
  });

  it('stock épuisé et offre hors dates', async () => {
    const o = await offer(1);
    await give('u1', 100);
    await give('u2', 100);
    await redeem(db, 'u1', o.id);
    await expect(redeem(db, 'u2', o.id)).rejects.toMatchObject({ status: 409 });
    expect(await balance(db, 'u2')).toBe(100);
    const later = await createOffer(db, { cafe: 'k1', title: 'Plus tard', cost: '1', stock: '1', starts: '2099-01-01' });
    await expect(redeem(db, 'u2', later.id)).rejects.toMatchObject({ status: 404 });
    await expect(createOffer(db, { cafe: 'k1', title: 'x', cost: '0', stock: '1' })).rejects.toThrow(OpsError);
  });

  it('validation par le gérant : code à usage unique, gérant d’un autre café refusé', async () => {
    const o = await offer();
    await give('u1', 100);
    const { code } = await redeem(db, 'u1', o.id);
    await db.insert(s.businessManagers).values([
      { cafeId: 'k1', userId: 'u2', grantedAt: NOW },
      { cafeId: 'k2', userId: 'u3', grantedAt: NOW },
    ]);
    await expect(validateCode(db, 'u3', code)).rejects.toMatchObject({ status: 403 });
    await expect(validateCode(db, 'u2', 'ZZZZ-ZZZZ')).rejects.toMatchObject({ status: 404 });
    expect(await validateCode(db, 'u2', code.toLowerCase().replace('-', ' '))).toMatchObject({ title: 'Un cookie', cafeId: 'k1' });
    await expect(validateCode(db, 'u2', code)).rejects.toBeInstanceOf(ShopError);
    await expect(validateCode(db, 'u2', code)).rejects.toMatchObject({ status: 409 });
  });
});
