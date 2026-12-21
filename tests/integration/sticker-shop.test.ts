import { eq } from 'drizzle-orm';
import { env } from 'cloudflare:workers';
import { beforeEach, describe, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { deleteAccount, exportAccount } from '../../src/domain/account';
import { evaluateBadges } from '../../src/domain/badges';
import { addVisit } from '../../src/domain/collection';
import { leaderboard, publicProfile, updateProfile } from '../../src/domain/leaderboard';
import { buySticker, myStickers, shopStickers, ShopError, STICKER_PRICES } from '../../src/domain/shop';
import { balance, credit } from '../../src/domain/woffees';
import { STICKERS } from '../../src/lib/stickers';
import { POST as postSticker } from '../../src/pages/api/shop/sticker';
import { apiCtx, LIEGE, NOW, seedUser, seedWorld } from '../helpers/fixtures';

let db: Db;
beforeEach(async () => {
  db = await seedWorld(3);
  await db.delete(s.user);
  for (const id of ['u1', 'u2']) await seedUser(db, id);
});

const give = (u: string, n: number, ref = 'test') => credit(db, u, n, 'test', ref);
const fails = async (p: Promise<unknown>, status: number) => {
  const e = await p.catch((x: unknown) => x) as ShopError;
  expect(e).toBeInstanceOf(ShopError);
  expect(e.status).toBe(status);
};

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
