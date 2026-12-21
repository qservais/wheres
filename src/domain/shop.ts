// Boutique : offres des cafés et stickers contre des woffees. Échange atomique (un seul batch D1), code à usage unique validé par le gérant.
import { and, desc, eq, gt, isNull, lte, or, sql } from 'drizzle-orm';
import type { Db } from '../db/client';
import { businessManagers, cafes, cities, offers, redemptions, stickerPurchases, woffeeLedger } from '../db/schema';
import { STICKERS, type StickerId } from '../lib/stickers';
import { ulid } from '../lib/id';
import { logAudit } from './audit';
import { balance } from './woffees';

export class ShopError extends Error {
  constructor(public status: 403 | 404 | 409 | 422, message: string) { super(message); }
}

const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // sans 0/O ni 1/I ; 32 symboles, donc pas de biais modulo

/** Code court lisible, ex. « K7MZ-3QXA » (32^8 ≈ 10^12 : collision négligeable, l'index unique la refuserait). */
export function newCode(): string {
  const c = [...crypto.getRandomValues(new Uint8Array(8))].map((b) => CODE_ALPHABET[b % 32]).join('');
  return `${c.slice(0, 4)}-${c.slice(4)}`;
}

export const normalizeCode = (raw: string) => {
  const c = raw.toUpperCase().replace(/[^A-Z0-9]/g, '');
  return c.length === 8 ? `${c.slice(0, 4)}-${c.slice(4)}` : c;
};

const isActive = (now: Date) => and(
  eq(offers.status, 'active'),
  or(isNull(offers.startsAt), lte(offers.startsAt, now)),
  or(isNull(offers.endsAt), gt(offers.endsAt, now)),
);

/** Offres actives, en stock et dans leurs dates. */
export function activeOffers(db: Db, now = new Date()) {
  return db.select({
    id: offers.id, title: offers.title, description: offers.description, cost: offers.cost, stock: offers.stock, endsAt: offers.endsAt,
    cafeId: cafes.id, cafeName: cafes.name, cafeSlug: cafes.slug, citySlug: cities.slug,
  }).from(offers).innerJoin(cafes, eq(cafes.id, offers.cafeId)).innerJoin(cities, eq(cities.id, cafes.cityId))
    .where(and(isActive(now), gt(offers.stock, 0))).orderBy(offers.cost);
}

/** Échange : redemption + stock − 1 + écriture négative, tout ou rien. Chaque étape ne s'applique que si la première a inséré. */
export async function redeem(db: Db, userId: string, offerId: string, now = new Date()) {
  const id = ulid();
  const code = newCode();
  const t = now.getTime();
  // D1 batch = une transaction. Requêtes préparées directes : drizzle 0.45 ne sait pas mettre db.run(sql) dans db.batch.
  const d1 = db.$client;
  const done = 'EXISTS (SELECT 1 FROM redemptions WHERE id = ?1)';
  await d1.batch([
    d1.prepare(`INSERT INTO redemptions (id, offer_id, user_id, code, created_at)
      SELECT ?1, o.id, ?2, ?3, ?4 FROM offers o
      WHERE o.id = ?5 AND o.status = 'active' AND o.stock > 0
        AND (o.starts_at IS NULL OR o.starts_at <= ?4) AND (o.ends_at IS NULL OR o.ends_at > ?4)
        AND (SELECT COALESCE(SUM(amount), 0) FROM woffee_ledger WHERE user_id = ?2) >= o.cost`).bind(id, userId, code, t, offerId),
    d1.prepare(`UPDATE offers SET stock = stock - 1 WHERE id = ?2 AND ${done}`).bind(id, offerId),
    d1.prepare(`INSERT INTO woffee_ledger (id, user_id, amount, reason, ref, created_at)
      SELECT ?2, ?3, -o.cost, 'redemption', ?1, ?4 FROM offers o WHERE o.id = ?5 AND ${done}`).bind(id, ulid(), userId, t, offerId),
  ]);
  if (await db.select({ id: redemptions.id }).from(redemptions).where(eq(redemptions.id, id)).get()) {
    const o = await db.select({ counterCode: offers.counterCode }).from(offers).where(eq(offers.id, offerId)).get();
    return { id, code: o?.counterCode ?? code, balance: await balance(db, userId) };
  }
  // Rien n'a été écrit : on explique pourquoi.
  const o = await db.select({ id: offers.id, stock: offers.stock }).from(offers).where(and(eq(offers.id, offerId), isActive(now))).get();
  if (!o) throw new ShopError(404, 'Offre indisponible.');
  if (o.stock <= 0) throw new ShopError(409, 'Stock épuisé.');
  throw new ShopError(422, 'Solde de woffees insuffisant.');
}

/** Échanges du membre (codes à montrer au comptoir). */
export function myRedemptions(db: Db, userId: string) {
  return db.select({ id: redemptions.id, code: sql<string>`COALESCE(${offers.counterCode}, ${redemptions.code})`, createdAt: redemptions.createdAt, usedAt: redemptions.usedAt, offerId: offers.id, title: offers.title, cost: offers.cost, cafeId: offers.cafeId })
    .from(redemptions).innerJoin(offers, eq(offers.id, redemptions.offerId))
    .where(eq(redemptions.userId, userId)).orderBy(desc(redemptions.createdAt));
}

/** Le gérant actif du café de l'offre marque le code utilisé. Un code ne sert qu'une fois. */
export async function validateCode(db: Db, managerUserId: string, rawCode: string, now = new Date()) {
  const r = await db.select({ id: redemptions.id, usedAt: redemptions.usedAt, cafeId: offers.cafeId, title: offers.title })
    .from(redemptions).innerJoin(offers, eq(offers.id, redemptions.offerId))
    .where(eq(redemptions.code, normalizeCode(rawCode))).get();
  if (!r) throw new ShopError(404, 'Code inconnu.');
  const manager = await db.select({ c: businessManagers.cafeId }).from(businessManagers)
    .where(and(eq(businessManagers.cafeId, r.cafeId), eq(businessManagers.userId, managerUserId), isNull(businessManagers.revokedAt))).get();
  if (!manager) throw new ShopError(403, 'Ce code concerne un autre café.');
  const used = await db.update(redemptions).set({ usedAt: now })
    .where(and(eq(redemptions.id, r.id), isNull(redemptions.usedAt))).returning({ id: redemptions.id });
  if (!used.length) throw new ShopError(409, 'Code déjà utilisé.');
  await logAudit(db, managerUserId, 'redemption.validate', 'redemption', r.id, { cafeId: r.cafeId });
  return { id: r.id, title: r.title, cafeId: r.cafeId, usedAt: now };
}

// ── Stickers de la boutique ──────────────────────────────────────────────────
// Table dédiée (sticker_purchases) plutôt qu'une offre sans café : pas de stock, pas de code, pas de reconstruction de `offers`.
// Un sticker acheté rejoint la collection (famille « Boutique ») ; ce n'est pas un badge : ni user_badges, ni classement.

/** Prix en woffees (une visite confirmée rapporte 30, un badge 50). */
export const STICKER_PRICES: Partial<Record<StickerId, number>> = {
  'lait-avoine': 60, 'pas-de-deca': 60, 'decaf-club': 60, 'double-shot': 60, 'cafe-dabord': 60, 'pause-cafe': 60, 'coffee-date': 60, 'cafe-velo': 60,
  moka: 90, 'pour-over': 90, 'flat-white': 90, 'cold-brew': 90, 'espresso-club': 90,
  brand: 120, 'random-cafe': 120,
};

/** Stickers en vente, du moins cher au plus cher, dans l'ordre du registre. */
export const shopStickers = () => STICKERS.flatMap((s) => (STICKER_PRICES[s.id] ? [{ ...s, price: STICKER_PRICES[s.id]! }] : []))
  .sort((a, b) => a.price - b.price);

/** Achat atomique : débit `sticker:<id>` et achat écrits ensemble, ou rien. Un seul achat par sticker et par membre. */
export async function buySticker(db: Db, userId: string, stickerId: string, now = new Date()) {
  const price = STICKER_PRICES[stickerId as StickerId];
  if (!price) throw new ShopError(404, 'Sticker indisponible.');
  const ledgerId = ulid();
  const t = now.getTime();
  const d1 = db.$client;
  // D1 batch = une transaction. Le débit n'est écrit que si le solde suffit et le sticker n'est pas déjà acquis ;
  // l'index unique (user, reason, ref) du journal départage deux achats simultanés.
  await d1.batch([
    d1.prepare(`INSERT INTO woffee_ledger (id, user_id, amount, reason, ref, created_at)
      SELECT ?1, ?2, ?3, 'sticker', 'sticker:' || ?4, ?5
      WHERE (SELECT COALESCE(SUM(amount), 0) FROM woffee_ledger WHERE user_id = ?2) >= ?6
        AND NOT EXISTS (SELECT 1 FROM sticker_purchases WHERE user_id = ?2 AND sticker_id = ?4)
      ON CONFLICT DO NOTHING`).bind(ledgerId, userId, -price, stickerId, t, price),
    d1.prepare(`INSERT INTO sticker_purchases (user_id, sticker_id, created_at)
      SELECT ?1, ?2, ?3 WHERE EXISTS (SELECT 1 FROM woffee_ledger WHERE id = ?4)`).bind(userId, stickerId, t, ledgerId),
  ]);
  if (await db.select({ id: woffeeLedger.id }).from(woffeeLedger).where(eq(woffeeLedger.id, ledgerId)).get()) {
    return { stickerId, price, balance: await balance(db, userId) };
  }
  const owned = await db.select({ s: stickerPurchases.stickerId }).from(stickerPurchases)
    .where(and(eq(stickerPurchases.userId, userId), eq(stickerPurchases.stickerId, stickerId))).get();
  if (owned) throw new ShopError(409, 'Ce sticker est déjà dans ta collection.');
  throw new ShopError(422, 'Solde de woffees insuffisant.');
}

/** Stickers achetés par le membre (collection, profil public, export). */
export function myStickers(db: Db, userId: string) {
  return db.select({ stickerId: stickerPurchases.stickerId, createdAt: stickerPurchases.createdAt }).from(stickerPurchases)
    .where(eq(stickerPurchases.userId, userId)).orderBy(stickerPurchases.createdAt);
}
