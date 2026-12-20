// Boutique : offres des cafés contre des woffees. Échange atomique (un seul batch D1), code à usage unique validé par le gérant.
import { and, desc, eq, gt, isNull, lte, or } from 'drizzle-orm';
import type { Db } from '../db/client';
import { businessManagers, cafes, cities, offers, redemptions } from '../db/schema';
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
    return { id, code, balance: await balance(db, userId) };
  }
  // Rien n'a été écrit : on explique pourquoi.
  const o = await db.select({ id: offers.id, stock: offers.stock }).from(offers).where(and(eq(offers.id, offerId), isActive(now))).get();
  if (!o) throw new ShopError(404, 'Offre indisponible.');
  if (o.stock <= 0) throw new ShopError(409, 'Stock épuisé.');
  throw new ShopError(422, 'Solde de woffees insuffisant.');
}

/** Échanges du membre (codes à montrer au comptoir). */
export function myRedemptions(db: Db, userId: string) {
  return db.select({ id: redemptions.id, code: redemptions.code, createdAt: redemptions.createdAt, usedAt: redemptions.usedAt, offerId: offers.id, title: offers.title, cost: offers.cost, cafeId: offers.cafeId })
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
