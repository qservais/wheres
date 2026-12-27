// Boutique : offres des cafés et stickers contre des woffees. Échange atomique (un seul batch D1), code à usage unique validé par le gérant.
import { and, desc, eq, gt, isNotNull, isNull, lte, or, sql } from 'drizzle-orm';
import type { Db } from '../db/client';
import { businessManagers, cafes, cities, offers, redemptions, stickerPurchases, woffeeLedger } from '../db/schema';
import { bonDates, bonDay, bonState, isLimited, retakeAt } from '../lib/offers';
import { partnerStickerOf, PREMIUM_STICKERS, STICKERS, type PremiumStickerId, type StickerId } from '../lib/stickers';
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

/** Suppose `cafes` joint : un café fermé, même pour un temps, ne vend plus de bon. */
const isActive = (now: Date) => and(
  eq(cafes.status, 'published'),
  eq(offers.status, 'active'),
  or(isNull(offers.startsAt), lte(offers.startsAt, now)),
  or(isNull(offers.endsAt), gt(offers.endsAt, now)),
);

/** Offres actives et dans leurs dates ; en stock seulement, sauf `soldOut` (la boutique affiche « Stock épuisé »). */
export function activeOffers(db: Db, now = new Date(), { soldOut = false } = {}) {
  return db.select({
    id: offers.id, title: offers.title, description: offers.description, cost: offers.cost, stock: offers.stock, endsAt: offers.endsAt,
    validityDays: offers.validityDays, cooldownDays: offers.cooldownDays, once: offers.once,
    cafeId: cafes.id, cafeName: cafes.name, cafeSlug: cafes.slug, cafeAddress: cafes.address, citySlug: cities.slug,
  }).from(offers).innerJoin(cafes, eq(cafes.id, offers.cafeId)).innerJoin(cities, eq(cities.id, cafes.cityId))
    .where(and(isActive(now), soldOut ? undefined : gt(offers.stock, 0))).orderBy(offers.cost);
}

const ULID = /^[0-7][0-9A-HJKMNP-TV-Z]{25}$/;

/**
 * Échange : bon + stock − 1 + écriture négative + sticker du café partenaire (une fois par membre), tout ou rien.
 * Chaque étape ne s'applique que si la première a inséré. Elle fige les conditions (offre avec règles) et refuse, dans la même transaction,
 * un second bon à utiliser, un délai qui court encore ou une offre à prendre une seule fois.
 * `key` (tirée à l'affichage du formulaire) devient l'id du bon : un double clic ou un renvoi rend le même bon, sans second débit.
 */
export async function redeem(db: Db, userId: string, offerId: string, now = new Date(), key = '') {
  const id = ULID.test(key) ? key : ulid();
  const code = newCode();
  const target = await db.select({ cafeId: offers.cafeId, endsAt: offers.endsAt, validityDays: offers.validityDays, cooldownDays: offers.cooldownDays, once: offers.once }).from(offers).where(eq(offers.id, offerId)).get();
  const sticker = target && partnerStickerOf(target.cafeId);
  const dates = target && bonDates(target, now);
  const t = now.getTime();
  // D1 batch = une transaction. Requêtes préparées directes : drizzle 0.45 ne sait pas mettre db.run(sql) dans db.batch.
  const d1 = db.$client;
  const done = (codeParam: number) => `EXISTS (SELECT 1 FROM redemptions WHERE id = ?1 AND code = ?${codeParam})`; // le code est propre à cet appel : faux sur un renvoi
  await d1.batch([
    d1.prepare(`INSERT INTO redemptions (id, offer_id, user_id, code, created_at, title, description, expires_at, again_at)
      SELECT ?1, o.id, ?2, ?3, ?4, CASE WHEN o.validity_days IS NOT NULL THEN o.title END, CASE WHEN o.validity_days IS NOT NULL THEN o.description END, ?6, ?7 FROM offers o JOIN cafes c ON c.id = o.cafe_id AND c.status = 'published'
      WHERE o.id = ?5 AND o.status = 'active' AND o.stock > 0
        AND (o.starts_at IS NULL OR o.starts_at <= ?4) AND (o.ends_at IS NULL OR o.ends_at > ?4)
        AND (SELECT COALESCE(SUM(amount), 0) FROM woffee_ledger WHERE user_id = ?2) >= o.cost
        AND ((o.once = 0 AND o.cooldown_days IS NULL) OR NOT EXISTS (SELECT 1 FROM redemptions r WHERE r.offer_id = o.id AND r.user_id = ?2
          AND (o.once = 1 OR r.again_at > ?4 OR (r.used_at IS NULL AND (r.expires_at IS NULL OR r.expires_at > ?4)))))
      ON CONFLICT (id) DO NOTHING`).bind(id, userId, code, t, offerId, (target?.validityDays ? dates?.expiresAt?.getTime() : null) ?? null, dates?.againAt?.getTime() ?? null),
    d1.prepare(`UPDATE offers SET stock = stock - 1 WHERE id = ?2 AND ${done(3)}`).bind(id, offerId, code),
    d1.prepare(`INSERT INTO woffee_ledger (id, user_id, amount, reason, ref, created_at)
      SELECT ?2, ?3, -o.cost, 'redemption', ?1, ?4 FROM offers o WHERE o.id = ?5 AND ${done(6)}`).bind(id, ulid(), userId, t, offerId, code),
    ...(sticker ? [d1.prepare(`INSERT INTO sticker_purchases (user_id, sticker_id, created_at)
      SELECT ?2, ?3, ?4 WHERE ${done(5)} ON CONFLICT DO NOTHING`).bind(id, userId, sticker.id, t, code)] : []),
  ]);
  const mine = (await myRedemptions(db, userId)).filter((r) => r.offerId === offerId);
  const bon = mine.find((r) => r.id === id);
  if (bon) return { id, code: bon.code, balance: await balance(db, userId), sticker: await stickerOfBon(db, userId, bon) };
  // Rien n'a été écrit : on explique pourquoi.
  const o = await db.select({ id: offers.id, stock: offers.stock }).from(offers).innerJoin(cafes, eq(cafes.id, offers.cafeId)).where(and(eq(offers.id, offerId), isActive(now))).get();
  if (!o) throw new ShopError(404, 'Offre indisponible.');
  if (isLimited(target!)) {
    if (mine.some((r) => bonState(r, now) === 'active')) throw new ShopError(409, 'Tu as déjà un bon à utiliser pour cette offre.');
    const again = retakeAt(target!, mine, now);
    if (again) throw new ShopError(409, again === 'never' ? 'Tu as déjà pris cette offre.' : `Disponible à nouveau le ${bonDay(again, 'fr')}.`);
  }
  if (o.stock <= 0) throw new ShopError(409, 'Stock épuisé.');
  throw new ShopError(422, 'Solde de woffees insuffisant.');
}

/** Sticker partenaire débloqué par ce bon précis, ou null (offre sans sticker, ou sticker déjà acquis avant) : écrits ensemble, ils ont le même instant. */
export async function stickerOfBon(db: Db, userId: string, bon: { cafeId: string; createdAt: Date }): Promise<string | null> {
  const id = partnerStickerOf(bon.cafeId)?.id;
  const got = id && (await myStickers(db, userId)).find((s) => s.stickerId === id);
  return got && +got.createdAt === +bon.createdAt ? got.stickerId : null;
}

/** Conditions d'un bon : celles figées à l'échange, ou celles de l'offre pour un bon d'avant. `offers` doit être joint. */
const bonTerms = {
  title: sql<string>`COALESCE(${redemptions.title}, ${offers.title})`,
  description: sql<string | null>`CASE WHEN ${redemptions.title} IS NULL THEN ${offers.description} ELSE ${redemptions.description} END`,
  endsAt: sql<Date | null>`CASE WHEN ${redemptions.title} IS NULL THEN ${offers.endsAt} ELSE ${redemptions.expiresAt} END`.mapWith(redemptions.expiresAt),
};

/**
 * Bons du membre, du plus récent au plus ancien, avec leur code. Deux modes, choisis par le café : code unique validé ici par le gérant,
 * ou code comptoir (`counter`) qu'il encode à sa propre caisse : le même pour tous, il ne prouve aucun usage et `usedAt` reste vide tant que le membre ne le déclare pas (`markBonUsed`).
 */
export function myRedemptions(db: Db, userId: string) {
  return db.select({ id: redemptions.id, code: sql<string>`COALESCE(${offers.counterCode}, ${redemptions.code})`, counter: sql<boolean>`${offers.counterCode} IS NOT NULL`.mapWith(Boolean), createdAt: redemptions.createdAt, usedAt: redemptions.usedAt, againAt: redemptions.againAt, offerId: offers.id, ...bonTerms, cost: offers.cost,
    cafeId: offers.cafeId, cafeName: cafes.name, cafeSlug: cafes.slug, cafeAddress: cafes.address, citySlug: cities.slug })
    .from(redemptions).innerJoin(offers, eq(offers.id, redemptions.offerId)).innerJoin(cafes, eq(cafes.id, offers.cafeId)).innerJoin(cities, eq(cities.id, cafes.cityId))
    .where(eq(redemptions.userId, userId)).orderBy(desc(redemptions.createdAt));
}

/** Le gérant actif du café de l'offre marque le code utilisé. Un code ne sert qu'une fois. */
export async function validateCode(db: Db, managerUserId: string, rawCode: string, now = new Date()) {
  const r = await db.select({ id: redemptions.id, usedAt: redemptions.usedAt, endsAt: bonTerms.endsAt, title: bonTerms.title, cafeId: offers.cafeId })
    .from(redemptions).innerJoin(offers, eq(offers.id, redemptions.offerId))
    .where(eq(redemptions.code, normalizeCode(rawCode))).get();
  if (!r) {
    const own = await db.select({ code: offers.counterCode }).from(offers)
      .innerJoin(businessManagers, and(eq(businessManagers.cafeId, offers.cafeId), eq(businessManagers.userId, managerUserId), isNull(businessManagers.revokedAt)))
      .where(isNotNull(offers.counterCode));
    if (own.some((o) => normalizeCode(o.code!) === normalizeCode(rawCode))) throw new ShopError(422, 'C’est ton code comptoir : encode-le à ta caisse, il n’y a rien à valider ici.');
    throw new ShopError(404, 'Code inconnu.');
  }
  const manager = await db.select({ c: businessManagers.cafeId }).from(businessManagers)
    .where(and(eq(businessManagers.cafeId, r.cafeId), eq(businessManagers.userId, managerUserId), isNull(businessManagers.revokedAt))).get();
  if (!manager) throw new ShopError(403, 'Ce code concerne un autre café.');
  if (bonState(r, now) === 'expired') throw new ShopError(409, 'Bon expiré.');
  const used = await db.update(redemptions).set({ usedAt: now })
    .where(and(eq(redemptions.id, r.id), isNull(redemptions.usedAt))).returning({ id: redemptions.id });
  if (!used.length) throw new ShopError(409, 'Code déjà utilisé.');
  await logAudit(db, managerUserId, 'redemption.validate', 'redemption', r.id, { cafeId: r.cafeId });
  return { id: r.id, title: r.title, cafeId: r.cafeId, usedAt: now };
}

/**
 * Le membre déclare lui-même son bon utilisé. Code comptoir seulement : le café ne le constate jamais ici, alors qu'un code unique reste validé par le gérant.
 * Renvoyé deux fois, le bon garde sa première date. Ne touche pas à `again_at` : la reprise d'une offre limitée ne vient pas plus tôt.
 */
export async function markBonUsed(db: Db, userId: string, bonId: string, now = new Date()) {
  const r = await db.select({ id: redemptions.id, usedAt: redemptions.usedAt, endsAt: bonTerms.endsAt, counter: offers.counterCode })
    .from(redemptions).innerJoin(offers, eq(offers.id, redemptions.offerId))
    .where(and(eq(redemptions.id, bonId), eq(redemptions.userId, userId))).get();
  if (!r) throw new ShopError(404, 'Bon introuvable.'); // celui d'un autre membre : rien n'est dit de plus
  if (r.counter === null) throw new ShopError(403, 'C’est le café qui valide ce bon, avec son code.');
  if (bonState(r, now) === 'expired') throw new ShopError(409, 'Bon expiré.');
  await db.update(redemptions).set({ usedAt: now }).where(and(eq(redemptions.id, r.id), isNull(redemptions.usedAt)));
  return { id: r.id, usedAt: r.usedAt ?? now };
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

/** Série du mois : prix décidés par Quentin le 27/12/2026 (issue 186). Purement décoratifs, la chevalière comprise : ni rang, ni couronne, ni gain. */
export const PREMIUM_PRICES: Record<PremiumStickerId, number> = {
  'premium-solo': 75, 'premium-doppio': 150, 'premium-turbo': 300,
  'premium-terrasse': 120, 'premium-oat-couture': 180, 'premium-ardoise': 150, 'premium-moka-retro': 120, 'premium-hors-service': 200,
  'premium-decaf': 250, 'premium-ca-moud': 160, 'premium-derniere': 200, 'premium-chevaliere': 999,
};
/** Évolutions : chaque étape s'achète après la précédente et toutes restent dans la collection. */
export const STICKER_REQUIRES: Partial<Record<PremiumStickerId, PremiumStickerId>> = { 'premium-doppio': 'premium-solo', 'premium-turbo': 'premium-doppio' };
const premiumName = (id: string) => PREMIUM_STICKERS.find((s) => s.id === id)!.name;

/** Série du mois, dans l'ordre du guide : les trois évolutions d'abord. */
export const premiumStickers = () => PREMIUM_STICKERS.map((s) => {
  const requires = STICKER_REQUIRES[s.id];
  return { ...s, price: PREMIUM_PRICES[s.id], requires: requires && { id: requires, name: premiumName(requires) } };
});

/** Les deux rayons de stickers, dans l'ordre de la page : la série du mois passe avant le catalogue. */
export interface ShopSticker { id: string; name: string; file: string; price: number; line?: string; requires?: { id: string; name: string } }
export const stickerSections = (): { id: string; text: string; intro: string; items: readonly ShopSticker[] }[] => [
  { id: 'serie', text: 'Série du mois', intro: 'Mauvaises habitudes, douze stickers. Solo, Doppio et Turbo s’obtiennent l’un après l’autre, et tu les gardes tous.', items: premiumStickers() },
  { id: 'stickers', text: 'Stickers', intro: 'Ils se voient sur ton profil public et ne comptent pas pour le classement.', items: shopStickers() },
];
/** Où en est un sticker pour ce membre (`solde` null : invité). Une étape se dit verrouillée avant de parler de solde. */
export function stickerState(x: ShopSticker, owned: Set<string>, solde: number | null) {
  const missing = solde === null ? 0 : Math.max(0, x.price - solde);
  return { state: owned.has(x.id) ? 'owned' : x.requires && !owned.has(x.requires.id) ? 'locked' : solde === null ? 'guest' : missing ? 'missing' : 'available', missing } as const;
}

/** Achat atomique : débit `sticker:<id>` et achat écrits ensemble, ou rien. Un seul achat par sticker et par membre. */
export async function buySticker(db: Db, userId: string, stickerId: string, now = new Date()) {
  // Object.hasOwn : un id comme « constructor » ne doit pas trouver de prix dans le prototype.
  const price = Object.hasOwn(PREMIUM_PRICES, stickerId) ? PREMIUM_PRICES[stickerId as PremiumStickerId] : Object.hasOwn(STICKER_PRICES, stickerId) ? STICKER_PRICES[stickerId as StickerId] : undefined;
  if (!price) throw new ShopError(404, 'Sticker indisponible.');
  const requires = STICKER_REQUIRES[stickerId as PremiumStickerId] ?? null;
  const ledgerId = ulid();
  const t = now.getTime();
  const d1 = db.$client;
  // D1 batch = une transaction. Le débit n'est écrit que si le solde suffit, le sticker n'est pas déjà acquis et l'étape d'avant l'est ;
  // l'index unique (user, reason, ref) du journal départage deux achats simultanés.
  await d1.batch([
    d1.prepare(`INSERT INTO woffee_ledger (id, user_id, amount, reason, ref, created_at)
      SELECT ?1, ?2, ?3, 'sticker', 'sticker:' || ?4, ?5
      WHERE (SELECT COALESCE(SUM(amount), 0) FROM woffee_ledger WHERE user_id = ?2) >= ?6
        AND NOT EXISTS (SELECT 1 FROM sticker_purchases WHERE user_id = ?2 AND sticker_id = ?4)
        AND (?7 IS NULL OR EXISTS (SELECT 1 FROM sticker_purchases WHERE user_id = ?2 AND sticker_id = ?7))
      ON CONFLICT DO NOTHING`).bind(ledgerId, userId, -price, stickerId, t, price, requires),
    d1.prepare(`INSERT INTO sticker_purchases (user_id, sticker_id, created_at)
      SELECT ?1, ?2, ?3 WHERE EXISTS (SELECT 1 FROM woffee_ledger WHERE id = ?4)`).bind(userId, stickerId, t, ledgerId),
  ]);
  if (await db.select({ id: woffeeLedger.id }).from(woffeeLedger).where(eq(woffeeLedger.id, ledgerId)).get()) {
    return { stickerId, price, balance: await balance(db, userId) };
  }
  const mine = new Set((await myStickers(db, userId)).map((x) => x.stickerId));
  if (mine.has(stickerId)) throw new ShopError(409, 'Ce sticker est déjà dans ta collection.');
  if (requires && !mine.has(requires)) throw new ShopError(409, `Obtiens d’abord ${premiumName(requires)}.`);
  throw new ShopError(422, 'Solde de woffees insuffisant.');
}

/** Stickers acquis hors badges : achetés à la boutique ou reçus avec l'offre d'un partenaire (collection, profil public, export). */
export function myStickers(db: Db, userId: string) {
  return db.select({ stickerId: stickerPurchases.stickerId, createdAt: stickerPurchases.createdAt }).from(stickerPurchases)
    .where(eq(stickerPurchases.userId, userId)).orderBy(stickerPurchases.createdAt);
}
