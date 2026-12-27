import { eq } from 'drizzle-orm';
import { env } from 'cloudflare:workers';
import { beforeEach, describe, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { deleteAccount, exportAccount } from '../../src/domain/account';
import { evaluateBadges } from '../../src/domain/badges';
import { addVisit } from '../../src/domain/collection';
import { leaderboard, publicProfile, updateProfile } from '../../src/domain/leaderboard';
import { appliquer, createOffer } from '../../scripts/ops/ops';
import { visitTicket } from '../../src/domain/ticket';
import { activeOffers, buySticker, markBonUsed, myRedemptions, myStickers, PREMIUM_PRICES, premiumStickers, redeem, shopStickers, ShopError, STICKER_PRICES, validateCode } from '../../src/domain/shop';
import { balance, credit } from '../../src/domain/woffees';
import { ulid } from '../../src/lib/id';
import { bonDates } from '../../src/lib/offers';
import { ownedSticker, PARTNER_STICKERS, PREMIUM_STICKERS, STICKERS, stickerSrc } from '../../src/lib/stickers';
import { POST as postRedeem } from '../../src/pages/api/shop/redeem';
import { POST as postSticker } from '../../src/pages/api/shop/sticker';
import { POST as postUsed } from '../../src/pages/api/shop/used';
import { apiCtx, LIEGE, NOW, seedUser, seedWorld } from '../helpers/fixtures';

let db: Db;
beforeEach(async () => {
  db = await seedWorld(3);
  await db.delete(s.user);
  for (const id of ['u1', 'u2']) await seedUser(db, id);
});

const PREMIUM_FILES = Object.keys(import.meta.glob('/public/brand/stickers/premium/*.svg')).map((p) => p.replace('/public', '')).sort();
const give = (u: string, n: number, ref = 'test') => credit(db, u, n, 'test', ref);
const fails = async (p: Promise<unknown>, status: number) => {
  const e = await p.catch((x: unknown) => x) as ShopError;
  expect(e).toBeInstanceOf(ShopError);
  expect(e.status).toBe(status);
};

describe('série du mois « Mauvaises habitudes » (issue 186)', () => {
  const owned = async (u = 'u1') => (await myStickers(db, u)).map((x) => x.stickerId);
  const post = async (stickerId: string) => {
    const fd = new FormData();
    fd.set('stickerId', stickerId);
    return postSticker(apiCtx(new Request('https://wheres.coffee/api/shop/sticker/', { method: 'POST', body: fd, headers: { accept: 'application/json' } }), await seedUser(db, 'u1')));
  };

  it('12 stickers en vente aux prix du guide, les trois évolutions d’abord, sans toucher aux 15 anciens', () => {
    const serie = premiumStickers();
    expect(serie.map((x) => [x.name, x.price, x.requires?.name])).toEqual([
      ['Solo', 75, undefined], ['Doppio', 150, 'Solo'], ['Turbo', 300, 'Doppio'],
      ['En terrasse', 120, undefined], ['Oat Couture', 180, undefined], ['Sur mon ardoise', 150, undefined], ['Moka rétro', 120, undefined], ['Hors service', 200, undefined],
      ['Décaf', 250, undefined], ['Ça moud', 160, undefined], ['La dernière', 200, undefined], ['La chevalière 999', 999, undefined],
    ]);
    expect(serie.slice(0, 3).reduce((n, x) => n + x.price, 0)).toBe(525);
    expect(Object.keys(PREMIUM_PRICES).sort()).toEqual(PREMIUM_STICKERS.map((x) => x.id).sort());
    // Aucun id partagé avec le registre ou les partenaires : Moka rétro n'est pas Moka.
    expect(new Set([...STICKERS, ...PARTNER_STICKERS, ...PREMIUM_STICKERS].map((x) => x.id)).size).toBe(STICKERS.length + PARTNER_STICKERS.length + 12);
    for (const x of serie) expect(x.line.length).toBeGreaterThan(5);
    expect(shopStickers()).toHaveLength(15);
  });

  it('Solo, puis Doppio, puis Turbo : 525 woffees au solde exact, chaque étape reste dans la collection', async () => {
    await give('u1', 525);
    expect(await buySticker(db, 'u1', 'premium-solo', NOW)).toEqual({ stickerId: 'premium-solo', price: 75, balance: 450 });
    expect((await buySticker(db, 'u1', 'premium-doppio', NOW)).balance).toBe(300);
    expect((await buySticker(db, 'u1', 'premium-turbo', NOW)).balance).toBe(0);
    expect((await owned()).sort()).toEqual(['premium-doppio', 'premium-solo', 'premium-turbo']);
    expect(ownedSticker('premium-turbo')?.info).toEqual({ name: 'Turbo', description: 'J’entends les couleurs.', family: 'boutique' });
  });

  it('prérequis absent : 409 avec le nom de l’étape, aucun débit, même avec le solde', async () => {
    await give('u1', 2000);
    const e = await buySticker(db, 'u1', 'premium-doppio', NOW).catch((x: ShopError) => x) as ShopError;
    expect([e.status, e.message]).toEqual([409, 'Obtiens d’abord Solo.']);
    await fails(buySticker(db, 'u1', 'premium-turbo', NOW), 409);
    await buySticker(db, 'u1', 'premium-solo', NOW);
    await fails(buySticker(db, 'u1', 'premium-turbo', NOW), 409); // Solo ne suffit pas pour Turbo
    expect(await balance(db, 'u1')).toBe(1925);
    expect(await owned()).toEqual(['premium-solo']);
    // Le Solo d'un autre membre n'ouvre rien.
    await give('u2', 2000);
    await fails(buySticker(db, 'u2', 'premium-doppio', NOW), 409);
    expect(await balance(db, 'u2')).toBe(2000);
  });

  it('solde insuffisant : 422, rien n’est écrit ; la chevalière coûte 999 et ne donne rien d’autre', async () => {
    await give('u1', 998);
    await fails(buySticker(db, 'u1', 'premium-chevaliere', NOW), 422);
    expect([await balance(db, 'u1'), await owned()]).toEqual([998, []]);
    await give('u1', 1, 'appoint');
    expect((await buySticker(db, 'u1', 'premium-chevaliere', NOW)).balance).toBe(0);
    expect(await db.select().from(s.woffeeLedger).where(eq(s.woffeeLedger.userId, 'u1'))).toHaveLength(3); // deux crédits de test, un débit
  });

  it('double appui simultané : un seul débit, y compris sur une étape à prérequis', async () => {
    await give('u1', 1000);
    await buySticker(db, 'u1', 'premium-solo', NOW);
    const results = await Promise.allSettled([1, 2, 3, 4].map(() => buySticker(db, 'u1', 'premium-doppio', NOW)));
    expect(results.filter((r) => r.status === 'fulfilled')).toHaveLength(1);
    expect(await balance(db, 'u1')).toBe(775);
    await fails(buySticker(db, 'u1', 'premium-doppio', NOW), 409);
  });

  it('deux achats différents en même temps : jamais plus que le solde, jamais Doppio sans Solo', async () => {
    await give('u1', 200);
    const deux = await Promise.allSettled([buySticker(db, 'u1', 'premium-terrasse', NOW), buySticker(db, 'u1', 'premium-ardoise', NOW)]);
    expect(deux.filter((r) => r.status === 'fulfilled')).toHaveLength(1);
    expect(await balance(db, 'u1')).toBeGreaterThanOrEqual(0);
    await give('u2', 225);
    await Promise.allSettled([buySticker(db, 'u2', 'premium-doppio', NOW), buySticker(db, 'u2', 'premium-solo', NOW)]);
    const mine = await owned('u2');
    expect(mine).toContain('premium-solo');
    expect(await balance(db, 'u2')).toBe(mine.includes('premium-doppio') ? 0 : 150);
  });

  it('lot 02 en réserve : invendable, même par requête directe, et absent de public/', async () => {
    await give('u2', 5000);
    for (const id of ['premium-ca-va', 'premium-ca-va-fort', 'premium-tres-bien', 'premium-royal-flush', 'premium-filtre', 'constructor', '__proto__']) {
      await fails(buySticker(db, 'u2', id, NOW), 404);
      expect(ownedSticker(id)).toBeUndefined();
    }
    expect(await balance(db, 'u2')).toBe(5000);
    expect(PREMIUM_FILES).toEqual(PREMIUM_STICKERS.map(stickerSrc).sort()); // les 12 du lot 01, rien du lot 02
    // Par la route aussi (limite de débit : deux appels seulement).
    await give('u1', 5000);
    expect((await post('premium-royal-flush')).status).toBe(404);
    expect((await post('premium-solo')).status).toBe(200);
    expect(await balance(db, 'u1')).toBe(4925);
  });

  it('anciens achats conservés : Moka et Moka rétro cohabitent, visibles au profil public', async () => {
    await give('u1', 300);
    await buySticker(db, 'u1', 'moka', NOW);
    await buySticker(db, 'u1', 'premium-moka-retro', new Date(+NOW + 1000));
    await updateProfile(db, 'u1', { handle: 'marie', profilePublic: true, rankingOptIn: true });
    expect((await publicProfile(db, 'marie'))?.shopStickers).toEqual(['moka', 'premium-moka-retro']);
    expect(await balance(db, 'u1')).toBe(90);
  });
});

describe('stickers de la boutique', () => {
  it('15 stickers en vente, prix 60 / 90 / 120, tous dans le registre', () => {
    const ids = new Set(STICKERS.map((x) => x.id));
    expect(shopStickers()).toHaveLength(15);
    for (const x of shopStickers()) expect(ids.has(x.id)).toBe(true);
    expect([STICKER_PRICES['lait-avoine'], STICKER_PRICES.moka, STICKER_PRICES.brand, STICKER_PRICES['random-cafe']]).toEqual([60, 90, 120, 120]);
    expect(STICKER_PRICES['belgium-club']).toBeUndefined(); // « bientôt »
  });

  it('achat : débit au journal et sticker dans la collection', async () => {
    await give('u1', 100);
    expect(await buySticker(db, 'u1', 'moka', NOW)).toEqual({ stickerId: 'moka', price: 90, balance: 10 });
    expect((await myStickers(db, 'u1')).map((x) => x.stickerId)).toEqual(['moka']);
    const debit = await db.select().from(s.woffeeLedger).where(eq(s.woffeeLedger.ref, 'sticker:moka'));
    expect(debit.map((r) => [r.reason, r.amount])).toEqual([['sticker', -90]]);
  });

  it('solde insuffisant : 422, rien n’est écrit', async () => {
    await give('u1', 59);
    await fails(buySticker(db, 'u1', 'lait-avoine', NOW), 422);
    expect(await balance(db, 'u1')).toBe(59);
    expect(await myStickers(db, 'u1')).toEqual([]);
  });

  it('double achat : 409, pas de second débit, même en simultané', async () => {
    await give('u1', 500);
    const results = await Promise.allSettled([1, 2, 3].map(() => buySticker(db, 'u1', 'brand', NOW)));
    expect(results.filter((r) => r.status === 'fulfilled')).toHaveLength(1);
    await fails(buySticker(db, 'u1', 'brand', NOW), 409);
    expect(await balance(db, 'u1')).toBe(380);
    expect(await myStickers(db, 'u1')).toHaveLength(1);
  });

  it('sticker hors boutique (badge, « bientôt », inconnu) : 404', async () => {
    await give('u1', 500);
    for (const id of ['first-sip', 'belgium-club', 'tamponne', 'nope']) await fails(buySticker(db, 'u1', id, NOW), 404);
    expect(await balance(db, 'u1')).toBe(500);
  });

  it('un sticker acheté n’est pas un badge : ni user_badges, ni classement, mais visible au profil public', async () => {
    await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-19', position: { lat: LIEGE.lat + 0.001, lon: LIEGE.lon, accuracy: 5 } });
    await updateProfile(db, 'u1', { handle: 'marie', profilePublic: true, rankingOptIn: true });
    await evaluateBadges(db, 'u1', NOW);
    await give('u1', 200);
    const badgesBefore = (await db.select().from(s.userBadges).where(eq(s.userBadges.userId, 'u1'))).map((b) => b.badgeId).sort();
    const cafesBefore = (await leaderboard(db)).find((r) => r.handle === 'marie')?.cafes;

    await buySticker(db, 'u1', 'cold-brew', NOW);
    const ev = await evaluateBadges(db, 'u1', NOW);
    expect(ev.newly).toEqual([]);
    expect(ev.awarded).not.toContain('cold-brew');
    expect((await db.select().from(s.userBadges).where(eq(s.userBadges.userId, 'u1'))).map((b) => b.badgeId).sort()).toEqual(badgesBefore);
    expect((await leaderboard(db)).find((r) => r.handle === 'marie')?.cafes).toBe(cafesBefore);
    const p = await publicProfile(db, 'marie');
    expect(p?.badges).not.toContain('cold-brew');
    expect(p?.shopStickers).toEqual(['cold-brew']);
  });

  it('export RGPD : achats inclus ; suppression du compte : achats supprimés (cascade)', async () => {
    await give('u1', 100);
    await buySticker(db, 'u1', 'pause-cafe', NOW);
    const data = await exportAccount(db, 'u1');
    expect(data?.stickerPurchases).toEqual([{ stickerId: 'pause-cafe', createdAt: NOW }]);
    expect(data?.woffees).toEqual(expect.arrayContaining([expect.objectContaining({ reason: 'sticker', ref: 'sticker:pause-cafe', amount: -60 })]));
    await deleteAccount(db, env.MEDIA, 'u1');
    expect(await db.select().from(s.stickerPurchases)).toEqual([]);
  });

  it('API : JSON 200 puis 409 ; sans JSON, redirection vers la boutique', async () => {
    const user = await seedUser(db, 'u2');
    await give('u2', 200);
    const req = (accept?: string) => {
      const fd = new FormData();
      fd.set('stickerId', 'flat-white');
      return postSticker(apiCtx(new Request('https://wheres.coffee/api/shop/sticker/', { method: 'POST', body: fd, headers: accept ? { accept } : {} }), user));
    };
    const ok = await req('application/json');
    expect(await ok.json()).toEqual({ stickerId: 'flat-white', price: 90, balance: 110 });
    const again = await req('application/json');
    expect(again.status).toBe(409);
    const html = await req();
    expect(html.status).toBe(303);
    expect(html.headers.get('location')).toMatch(/^\/fr\/boutique\/\?erreur=/);
  });
});

describe('offre d’un café partenaire', () => {
  const [yosh] = PARTNER_STICKERS;
  let offerId: string;
  const count = async () => ({
    bons: (await db.select().from(s.redemptions)).length,
    stock: (await db.select().from(s.offers).where(eq(s.offers.id, offerId)))[0].stock,
    solde: await balance(db, 'u1'),
    stickers: (await myStickers(db, 'u1')).map((x) => x.stickerId),
  });
  beforeEach(async () => {
    const [k1] = await db.select().from(s.cafes).where(eq(s.cafes.id, 'k1'));
    await db.insert(s.cafes).values({ ...k1, id: yosh.cafeId, slug: 'yosh', name: 'The Coffee Liège (Yosh Club)' }).onConflictDoNothing();
    await db.delete(s.offers);
    offerId = (await createOffer(db, { cafe: yosh.cafeId, titre: '-5 % sur ta commande', prix: '120', stock: '30' })).id;
  });

  const ancienne = () => db.update(s.offers).set({ validityDays: null, cooldownDays: null, once: false }); // offre d'avant les règles

  it('premier échange : bon, débit, stock et sticker ensemble ; le second donne un bon sans second sticker', async () => {
    await ancienne();
    await give('u1', 300);
    expect(await redeem(db, 'u1', offerId, NOW)).toMatchObject({ balance: 180, sticker: yosh.id });
    expect(await redeem(db, 'u1', offerId, new Date(+NOW + 1000))).toMatchObject({ balance: 60, sticker: null });
    expect(await count()).toEqual({ bons: 2, stock: 28, solde: 60, stickers: [yosh.id] });
  });

  it('échange refusé (solde, stock, dates) : aucun sticker', async () => {
    await give('u1', 119);
    await fails(redeem(db, 'u1', offerId, NOW), 422);
    await give('u1', 500, 'encore');
    await db.update(s.offers).set({ stock: 0 });
    await fails(redeem(db, 'u1', offerId, NOW), 409);
    expect(await activeOffers(db, NOW)).toHaveLength(0);
    expect(await activeOffers(db, NOW, { soldOut: true })).toHaveLength(1);
    await db.update(s.offers).set({ stock: 5, endsAt: NOW });
    await fails(redeem(db, 'u1', offerId, NOW), 404);
    expect(await count()).toEqual({ bons: 0, stock: 5, solde: 619, stickers: [] });
  });

  it('même clé, même en simultané : un seul bon, un seul débit, le sticker annoncé à chaque réponse', async () => {
    await give('u1', 500);
    const key = ulid();
    const all = await Promise.all([1, 2, 3].map(() => redeem(db, 'u1', offerId, new Date(), key)));
    for (const r of all) expect(r).toEqual({ ...all[0], id: key, sticker: yosh.id });
    expect(await count()).toEqual({ bons: 1, stock: 29, solde: 380, stickers: [yosh.id] });
    await give('u2', 500);
    await expect(redeem(db, 'u2', offerId, NOW, key)).rejects.toBeInstanceOf(ShopError); // la clé d'un autre ne donne ni bon ni débit
    expect(await balance(db, 'u2')).toBe(500);
  });

  it('dernier bon, deux membres en même temps : un seul l’obtient', async () => {
    await db.update(s.offers).set({ stock: 1 });
    await give('u1', 200); await give('u2', 200);
    const r = await Promise.allSettled([redeem(db, 'u1', offerId), redeem(db, 'u2', offerId)]);
    expect(r.filter((x) => x.status === 'fulfilled')).toHaveLength(1);
    expect((await balance(db, 'u1')) + (await balance(db, 'u2'))).toBe(280);
    expect(await db.select().from(s.stickerPurchases)).toHaveLength(1);
  });

  it('bon utilisé ou expiré : le sticker reste ; un bon expiré est refusé au café', async () => {
    await ancienne();
    await give('u1', 300);
    await db.insert(s.businessManagers).values({ cafeId: yosh.cafeId, userId: 'u2', grantedAt: NOW });
    const a = await redeem(db, 'u1', offerId, NOW), b = await redeem(db, 'u1', offerId, NOW);
    await validateCode(db, 'u2', a.code, NOW);
    await db.update(s.offers).set({ endsAt: NOW });
    await fails(validateCode(db, 'u2', b.code, NOW), 409);
    expect((await myRedemptions(db, 'u1')).find((x) => x.id === b.id)?.usedAt).toBeNull();
    expect((await myStickers(db, 'u1')).map((x) => x.stickerId)).toEqual([yosh.id]);
  });

  it('profil public : le sticker, jamais le bon ni son code ; aucun effet sur les stickers gagnés ni les cafés comptés', async () => {
    await updateProfile(db, 'u1', { handle: 'marie', profilePublic: true, rankingOptIn: true });
    await give('u1', 200);
    const { code, id } = await redeem(db, 'u1', offerId, NOW);
    const p = await publicProfile(db, 'marie');
    expect(p?.shopStickers).toEqual([yosh.id]);
    expect(p).toMatchObject({ badges: [], confirmedCafes: 0 });
    for (const secret of [code, id, 'WHERE5']) expect(JSON.stringify(p)).not.toContain(secret);
    expect(await db.select().from(s.visits).where(eq(s.visits.userId, 'u1'))).toEqual([]);
    expect(await leaderboard(db)).toEqual([]);
  });

  it('café sans sticker signature : le bon seul', async () => {
    const o = await createOffer(db, { cafe: 'k1', titre: 'Un cookie', prix: '10', stock: '1' });
    await give('u1', 10);
    expect((await redeem(db, 'u1', o.id)).sticker).toBeNull();
    expect(await myStickers(db, 'u1')).toEqual([]);
  });

  it('API : la clé du formulaire est reprise, la redirection ne porte pas le code', async () => {
    const user = await seedUser(db, 'u2');
    await give('u2', 500);
    const key = ulid();
    const send = () => { const fd = new FormData(); fd.set('offerId', offerId); fd.set('key', key); return postRedeem(apiCtx(new Request('https://wheres.coffee/api/shop/redeem/', { method: 'POST', body: fd }), user)); };
    for (const r of [await send(), await send()]) expect([r.status, r.headers.get('location')]).toEqual([303, `/fr/boutique/?echange=${key}`]);
    expect(await balance(db, 'u2')).toBe(380);
  });

  it('ops : corriger le texte ne touche ni au prix ni au stock', async () => {
    await appliquer(db, 'offre corriger', { offre: offerId, description: 'Présente ton code au moment de payer.' });
    expect((await db.select().from(s.offers))[0]).toMatchObject({ title: '-5 % sur ta commande', description: 'Présente ton code au moment de payer.', cost: 120, stock: 30 });
  });
});

describe('règles d’une nouvelle offre', () => {
  const J = 864e5;
  const make = (extra: Record<string, string> = {}, stock = '9') => createOffer(db, { cafe: 'k1', titre: 'Un cookie', description: 'Au choix.', prix: '10', stock, ...extra });
  const etat = async (id: string) => ({ solde: await balance(db, 'u1'), stock: (await db.select().from(s.offers).where(eq(s.offers.id, id)))[0].stock, bons: (await myRedemptions(db, 'u1')).length });
  const use = (code: string, at: Date) => db.update(s.redemptions).set({ usedAt: at }).where(eq(s.redemptions.code, code));
  beforeEach(async () => { await db.delete(s.offers); await give('u1', 100); });

  it('30 jours par défaut ; plusieurs demandes simultanées : un bon, un débit, un stock', async () => {
    const o = await make();
    expect(o).toMatchObject({ validityDays: 30, cooldownDays: 30, once: false });
    const rs = await Promise.allSettled([1, 2, 3].map(() => redeem(db, 'u1', o.id, NOW)));
    expect(rs.filter((r) => r.status === 'fulfilled')).toHaveLength(1);
    expect(await etat(o.id)).toEqual({ solde: 90, stock: 8, bons: 1 });
    await fails(redeem(db, 'u1', o.id, NOW), 409);
    await give('u2', 10);
    await redeem(db, 'u2', o.id, NOW); // la limite est par membre
  });

  it('rejeu de la même clé : le même bon, même quand la limite est atteinte', async () => {
    const o = await make(), key = ulid(), a = await redeem(db, 'u1', o.id, NOW, key);
    expect(await redeem(db, 'u1', o.id, NOW, key)).toMatchObject({ id: key, code: a.code, balance: 90 });
    expect(await etat(o.id)).toEqual({ solde: 90, stock: 8, bons: 1 });
  });

  for (const jours of [7, 30]) it(`utilisé le premier jour : bloqué jusqu’à l’instant exact, ${jours} jours`, async () => {
    const o = await make({ validite: String(jours), delai: String(jours) }), { againAt } = bonDates(o, NOW);
    await use((await redeem(db, 'u1', o.id, NOW)).code, NOW);
    await expect(redeem(db, 'u1', o.id, new Date(+againAt! - 1))).rejects.toMatchObject({ status: 409, message: expect.stringContaining('Disponible à nouveau le') });
    expect(await etat(o.id)).toEqual({ solde: 90, stock: 8, bons: 1 });
    await redeem(db, 'u1', o.id, againAt!);
    expect(await etat(o.id)).toEqual({ solde: 80, stock: 7, bons: 2 });
  });

  it('un bon encore à utiliser bloque, même sans délai en cours ; un délai plus court que la validité est refusé à la création', async () => {
    await expect(make({ delai: '7' })).rejects.toThrow(/plus court/);
    const { id } = await make();
    const [o] = await db.update(s.offers).set({ cooldownDays: 7 }).where(eq(s.offers.id, id)).returning(), { againAt, expiresAt } = bonDates(o, NOW);
    await redeem(db, 'u1', o.id, NOW);
    await expect(redeem(db, 'u1', o.id, againAt!)).rejects.toMatchObject({ message: 'Tu as déjà un bon à utiliser pour cette offre.' });
    await redeem(db, 'u1', o.id, expiresAt!);
  });

  it('une seule fois à vie', async () => {
    const o = await make({ delai: 'vie' });
    expect(o).toMatchObject({ once: true, cooldownDays: null });
    await use((await redeem(db, 'u1', o.id, NOW)).code, NOW);
    await fails(redeem(db, 'u1', o.id, new Date(+NOW + 4000 * J)), 409);
    expect(await etat(o.id)).toEqual({ solde: 90, stock: 8, bons: 1 });
  });

  it('fin de vente et échéance sont distinctes ; le gérant refuse un bon à l’instant de son échéance', async () => {
    const o = await make({ fin: '2099-01-31' }), last = new Date(+o.endsAt! - 1);
    await db.insert(s.businessManagers).values({ cafeId: 'k1', userId: 'u2', grantedAt: NOW });
    const { code } = await redeem(db, 'u1', o.id, last), { expiresAt } = bonDates(o, last);
    expect(+expiresAt!).toBeGreaterThan(+o.endsAt! + 29 * J);
    await fails(redeem(db, 'u2', o.id, o.endsAt!), 404);
    await fails(validateCode(db, 'u2', code, expiresAt!), 409);
    await validateCode(db, 'u2', code, new Date(+expiresAt! - 1));
  });

  it('vente finie avant la fin du délai : aucune date promise', async () => {
    const o = await make({ fin: '2099-01-31' }), last = new Date(+o.endsAt! - 2);
    await use((await redeem(db, 'u1', o.id, last)).code, last);
    await expect(redeem(db, 'u1', o.id, new Date(+last + 1))).rejects.toMatchObject({ status: 409, message: 'Tu as déjà pris cette offre.' });
  });

  it('modifier l’offre ne change ni le texte ni l’échéance d’un bon déjà pris', async () => {
    const o = await make();
    await redeem(db, 'u1', o.id, NOW);
    const [avant] = await myRedemptions(db, 'u1');
    expect(avant).toMatchObject({ title: 'Un cookie', description: 'Au choix.', endsAt: bonDates(o, NOW).expiresAt });
    await db.update(s.offers).set({ title: 'Autre', description: null, endsAt: NOW, validityDays: 1, cooldownDays: 1 });
    expect((await myRedemptions(db, 'u1'))[0]).toEqual(avant);
  });

  it('bon et offre d’avant : il suit son offre et se reprend sans limite', async () => {
    const o = await make({ fin: '2099-01-31' });
    await db.update(s.offers).set({ validityDays: null, cooldownDays: null });
    await db.insert(s.redemptions).values({ id: 'vieux', offerId: o.id, userId: 'u1', code: 'AAAA-AAAA', createdAt: NOW });
    expect((await myRedemptions(db, 'u1'))[0]).toMatchObject({ title: 'Un cookie', description: 'Au choix.', endsAt: o.endsAt, againAt: null });
    await redeem(db, 'u1', o.id, NOW);
    await redeem(db, 'u1', o.id, NOW);
    expect((await myRedemptions(db, 'u1')).every((r) => +r.endsAt! === +o.endsAt!)).toBe(true);
  });
});

describe('deux modes de code, choisis par le café', () => {
  const offer = async (cafe: string) => createOffer(db, { cafe, titre: 'Un cookie', prix: '10', stock: '5', statut: 'active' });

  it('code unique : validé une fois par le gérant, l’usage est constaté', async () => {
    const o = await offer('k1');
    await db.insert(s.businessManagers).values({ cafeId: 'k1', userId: 'u2', grantedAt: NOW });
    await give('u1', 50);
    const { code } = await redeem(db, 'u1', o.id);
    expect((await myRedemptions(db, 'u1'))[0]).toMatchObject({ code, counter: false, usedAt: null });
    await validateCode(db, 'u2', code);
    expect((await myRedemptions(db, 'u1'))[0].usedAt).not.toBeNull();
  });

  it('code comptoir : le même pour tous, jamais marqué utilisé, et le gérant sait qu’il va dans sa caisse', async () => {
    const o = await offer('k2');
    await db.update(s.offers).set({ counterCode: 'CAFE5' }).where(eq(s.offers.id, o.id));
    await db.insert(s.businessManagers).values({ cafeId: 'k2', userId: 'u2', grantedAt: NOW });
    for (const u of ['u1', 'u2']) { await give(u, 50); expect((await redeem(db, u, o.id)).code).toBe('CAFE5'); }
    await fails(validateCode(db, 'u2', 'cafe5'), 422);
    await fails(validateCode(db, 'u1', 'cafe5'), 404); // un autre membre n'apprend rien
    expect((await myRedemptions(db, 'u1'))[0]).toMatchObject({ counter: true, usedAt: null });
  });

  describe('code comptoir : le membre déclare son bon utilisé', () => {
    const J = 864e5;
    const comptoir = async (extra: Record<string, string> = {}) => {
      const o = await createOffer(db, { cafe: 'k2', titre: 'Un cookie', prix: '10', stock: '5', statut: 'active', ...extra });
      return (await db.update(s.offers).set({ counterCode: 'CAFE5' }).where(eq(s.offers.id, o.id)).returning())[0];
    };
    const bon = async (id: string) => (await db.select().from(s.redemptions).where(eq(s.redemptions.id, id)))[0];
    beforeEach(async () => { await db.delete(s.offers); await give('u1', 50); });

    it('marqué à l’instant donné, il quitte les bons à utiliser ; renvoyé, il garde sa première date', async () => {
      const { id } = await redeem(db, 'u1', (await comptoir()).id, NOW), at = new Date(+NOW + J);
      expect(await markBonUsed(db, 'u1', id, at)).toEqual({ id, usedAt: at });
      expect((await myRedemptions(db, 'u1'))[0]).toMatchObject({ id, counter: true, usedAt: at });
      expect(await markBonUsed(db, 'u1', id, new Date(+at + J))).toEqual({ id, usedAt: at });
      await Promise.all([1, 2].map((n) => markBonUsed(db, 'u1', id, new Date(+at + n * J))));
      expect((await bon(id)).usedAt).toEqual(at);
      expect(await balance(db, 'u1')).toBe(40); // ni remboursement ni second débit
    });

    it('bon d’un autre membre ou inconnu : 404, rien n’est écrit', async () => {
      const { id } = await redeem(db, 'u1', (await comptoir()).id, NOW);
      await fails(markBonUsed(db, 'u2', id, NOW), 404);
      await fails(markBonUsed(db, 'u1', 'inconnu', NOW), 404);
      expect((await bon(id)).usedAt).toBeNull();
    });

    it('bon à code unique : 403, le gérant seul le valide', async () => {
      const o = await offer('k1');
      await db.insert(s.businessManagers).values({ cafeId: 'k1', userId: 'u2', grantedAt: NOW });
      const { id, code } = await redeem(db, 'u1', o.id, NOW);
      await fails(markBonUsed(db, 'u1', id, NOW), 403);
      expect((await bon(id)).usedAt).toBeNull();
      await validateCode(db, 'u2', code, NOW);
      await fails(markBonUsed(db, 'u1', id, NOW), 403); // même déjà validé
    });

    it('bon expiré : 409 dès l’instant de l’échéance, accepté juste avant', async () => {
      const o = await comptoir(), { expiresAt } = bonDates(o, NOW), { id } = await redeem(db, 'u1', o.id, NOW);
      await fails(markBonUsed(db, 'u1', id, expiresAt!), 409);
      expect((await bon(id)).usedAt).toBeNull();
      await markBonUsed(db, 'u1', id, new Date(+expiresAt! - 1));
    });

    it('offre limitée : déclaré utilisé le jour même, il ne se reprend pas avant la date promise, ni jamais si c’est une seule fois', async () => {
      const o = await comptoir(), { againAt } = bonDates(o, NOW), { id } = await redeem(db, 'u1', o.id, NOW);
      await markBonUsed(db, 'u1', id, NOW);
      expect((await bon(id)).againAt).toEqual(againAt);
      await expect(redeem(db, 'u1', o.id, new Date(+againAt! - 1))).rejects.toMatchObject({ status: 409, message: expect.stringContaining('Disponible à nouveau le') });
      expect(await balance(db, 'u1')).toBe(40);
      await redeem(db, 'u1', o.id, againAt!);

      await db.delete(s.redemptions);
      const once = await comptoir({ delai: 'vie' });
      await markBonUsed(db, 'u1', (await redeem(db, 'u1', once.id, NOW)).id, NOW);
      await fails(redeem(db, 'u1', once.id, new Date(+NOW + 4000 * J)), 409);
    });

    it('ticket de tampon : le bon à utiliser dans ce café, rien pour un autre café, un code unique ou un bon déjà déclaré', async () => {
      const { id } = await redeem(db, 'u1', (await comptoir()).id);
      await redeem(db, 'u1', (await offer('k1')).id);
      const ticket = async (cafe: string) => (await visitTicket(db, 'u1', cafe, NOW, NOW, 'fr')).bon;
      expect(await ticket('k2')).toEqual({ id, title: 'Un cookie' });
      expect(await ticket('k1')).toBeNull();
      expect(await ticket('k3')).toBeNull();
      await markBonUsed(db, 'u1', id);
      expect(await ticket('k2')).toBeNull();
    });

    it('API : JSON, puis redirection vers `next` (ancre gardée), le refus en `?erreur=`', async () => {
      const { id } = await redeem(db, 'u1', (await comptoir()).id);
      const post = (user: string, json = false) => postUsed(apiCtx(new Request('https://wheres.coffee/api/shop/used/', { method: 'POST',
        body: new URLSearchParams({ bon: id, next: `/fr/passport/portefeuille/#bon-${id}` }), headers: json ? { accept: 'application/json' } : {} }), { id: user }));
      const refus = await post('u2');
      expect([refus.status, refus.headers.get('location')]).toEqual([303, `/fr/passport/portefeuille/?erreur=Bon+introuvable.#bon-${id}`]);
      expect((await post('u2', true)).status).toBe(404);
      expect((await bon(id)).usedAt).toBeNull();
      const ok = await post('u1');
      expect([ok.status, ok.headers.get('location')]).toEqual([303, `/fr/passport/portefeuille/#bon-${id}`]);
      expect(await (await post('u1', true)).json()).toMatchObject({ id, usedAt: (await bon(id)).usedAt!.toISOString() });
    });
  });

  it('dernier exemplaire, deux membres en même temps : un seul bon, un seul débit', async () => {
    const o = await createOffer(db, { cafe: 'k3', titre: 'Un filtre', prix: '10', stock: '1', statut: 'active' });
    for (const u of ['u1', 'u2']) await give(u, 50);
    const rs = await Promise.allSettled(['u1', 'u2'].map((u) => redeem(db, u, o.id)));
    expect(rs.filter((r) => r.status === 'fulfilled')).toHaveLength(1);
    expect(await balance(db, 'u1') + await balance(db, 'u2')).toBe(90);
  });
});
