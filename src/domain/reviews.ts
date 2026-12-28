// Avis des membres : réservés à une visite confirmée, publiés tout de suite, masqués dès le signalement d'un membre (file ops).
import { and, desc, eq, inArray, isNull, notInArray, or, sql } from 'drizzle-orm';
import type { Db } from '../db/client';
import { businessManagers, type CafeMenu, cafes, cities, reviewReplies, reviewReports, reviews, user, userBlocks, visits, woffeeLedger } from '../db/schema';
import { ulid } from '../lib/id';
import { logAudit } from './audit';
import { NotFoundError, VISIBLE_CAFE_STATUS, visibleCafe } from './collection';
import { unfriend } from './friends';
import { credit, reversalFor, WOFFEE_RULES } from './woffees';

export const REVIEW_TAGS = ['espresso', 'filtre', 'calme-pour-travailler', 'brunch', 'terrasse', 'accueil', 'wifi', 'patisseries', 'vegetal', 'matcha', 'lunch', 'ambiance', 'chiens', 'a-emporter', 'prix'] as const;
const TAG_LABELS: Record<(typeof REVIEW_TAGS)[number], string> = {
  espresso: 'Bon espresso', filtre: 'Bon filtre', 'calme-pour-travailler': 'Bon pour travailler', brunch: 'Bon brunch', terrasse: 'Terrasse agréable',
  accueil: 'Accueil sympa', wifi: 'Wi-Fi fiable', patisseries: 'Bonnes pâtisseries', vegetal: 'Du choix en végétal', matcha: 'Bon matcha',
  lunch: 'Bon lunch', ambiance: 'Belle ambiance', chiens: 'Chiens bienvenus', 'a-emporter': 'Pratique à emporter', prix: 'Bon rapport qualité-prix',
};
/** Libellé affiché d'une étiquette d'avis. */
export const reviewTagLabel = (t: string) => TAG_LABELS[t as keyof typeof TAG_LABELS] ?? t;
/** Boire et manger : la preuve à trouver dans le menu, et l'attribut sourcé du café qui la vaut. */
const SERVED: Partial<Record<(typeof REVIEW_TAGS)[number], { menu: RegExp; attr?: string }>> = {
  espresso: { menu: /\be[sx]presso\b/ },
  filtre: { menu: /\b(filtre|v60|batch brew|hand brew|chemex|aeropress)\b/, attr: 'filtre' },
  matcha: { menu: /\bmatchas?\b/, attr: 'matcha' },
  brunch: { menu: /\bbrunch\b/, attr: 'brunch' },
  lunch: { menu: /\b(lunch|sandwichs?|bagels?|panini|salades?|soupe|potage|quiche|croque|sando|pistolets?)\b/ },
  patisseries: { menu: /\b(patisseries?|cookies?|brownie|cakes?|cheesecake|muffins?|gateau|tartes?|croissant|cinnamon roll)\b/, attr: 'patisserie' },
  vegetal: { menu: /\b(vegetal|vegetarien(ne)?|vege|vegan)\b/ },
};
/** Étiquettes à proposer pour ce café : à boire et à manger, seulement ce que son menu ou ses attributs prouvent, plus le lieu et le pratique. Rien de prouvé : aucune étiquette, on écrit directement. */
export function tagsFor(cafe: { menu: CafeMenu | null; tags: string[] }): (typeof REVIEW_TAGS)[number][] {
  const text = (cafe.menu?.sections ?? []).flatMap((s) => [s.name, ...s.items.flatMap((i) => [i.name, i.note ?? ''])]).join(' | ')
    .normalize('NFD').replace(/\p{M}/gu, '').toLowerCase().replace(/laits? vegeta(l|ux)/g, ''); // un lait végétal n'est pas un plat
  const served = REVIEW_TAGS.filter((t) => { const s = SERVED[t]; return s && (s.menu.test(text) || (!!s.attr && cafe.tags.includes(s.attr))); });
  return served.length ? REVIEW_TAGS.filter((t) => !SERVED[t] || served.includes(t)) : [];
}
/** Les étiquettes rangées par sujet, pour qu'on comprenne d'un coup d'œil ce qu'on coche. */
const TAG_GROUPS: [string, (typeof REVIEW_TAGS)[number][]][] = [
  ['À boire', ['espresso', 'filtre', 'matcha']],
  ['À manger', ['brunch', 'lunch', 'patisseries', 'vegetal']],
  ['Le lieu', ['accueil', 'ambiance', 'terrasse', 'calme-pour-travailler', 'wifi', 'chiens']],
  ['Pratique', ['a-emporter', 'prix']],
];
/** Ce que le formulaire propose. Un choix déjà fait (`chosen`) reste proposé, même si le menu a changé depuis : le modifier ne doit pas l'effacer. */
export function tagGroups(cafe: { menu: CafeMenu | null; tags: string[] }, chosen: string[] = []) {
  const offered = new Set<string>([...tagsFor(cafe), ...chosen]);
  return TAG_GROUPS.map(([name, ids]) => [name, ids.filter((t) => offered.has(t))] as const).filter(([, ids]) => ids.length);
}
export const REVIEW_MAX = 280;
export const REPLY_MAX = 500;

export class ReviewError extends Error {
  constructor(public status: 403 | 404 | 409 | 422, message: string) { super(message); }
}

const URL_RE = /https?:\/\/|www\.|\b[a-z0-9-]+\.(?:com|be|fr|net|org|eu|io|nl|lu|ch|app|info)\b/i;
const EMAIL_RE = /[^\s@]+@[^\s@]+\.[^\s@]+/;
const PHONE_RE = /(?:\+|\b)\d(?:[\s./-]?\d){7,}/;
const INSULT_RE = /\b(?:connard|connasse|salope|salaud|pute|putain|encule|batard|fdp|ntm|nique|niquer|abruti|fuck\w*|shit|bitch|asshole|cunt|bastard|dickhead|motherfucker)s?\b/;

/** Texte nettoyé (1 à `max` caractères, sans lien, e-mail, téléphone ni injure), sinon ReviewError 422. */
export function cleanText(raw: string, max: number): string {
  const t = raw.trim().replace(/\s+/g, ' ');
  if (!t) throw new ReviewError(422, 'Écris quelques mots, même trois.');
  if (t.length > max) throw new ReviewError(422, `${max} caractères maximum.`);
  if (URL_RE.test(t)) throw new ReviewError(422, 'Les liens ne sont pas acceptés.');
  if (EMAIL_RE.test(t)) throw new ReviewError(422, 'Les adresses e-mail ne sont pas acceptées.');
  if (PHONE_RE.test(t)) throw new ReviewError(422, 'Les numéros de téléphone ne sont pas acceptés.');
  if (INSULT_RE.test(t.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase())) throw new ReviewError(422, 'Merci de reformuler sans propos injurieux.');
  return t;
}

function cleanTags(raw: string[]): string[] {
  const tags = [...new Set(raw.map((t) => t.trim()).filter(Boolean))];
  const bad = tags.find((t) => !(REVIEW_TAGS as readonly string[]).includes(t));
  if (bad) throw new ReviewError(422, `Tag inconnu : ${bad}`);
  return tags;
}

/** Un avis exige une visite confirmée sur place. */
const mayReview = async (db: Db, userId: string, cafeId: string) => !!(await db.select({ id: visits.id }).from(visits)
  .where(and(eq(visits.userId, userId), eq(visits.cafeId, cafeId), eq(visits.confirmation, 'confirmed'))).get());

/** De quoi écrire un avis dans l'app : le droit, la longueur, les étiquettes rangées et nommées. null : café inconnu. */
export async function reviewForm(db: Db, userId: string, cafeId: string, chosen?: string[]) {
  const [cafe, canWrite] = await Promise.all([db.select({ menu: cafes.menu, tags: cafes.tags }).from(cafes).where(and(eq(cafes.id, cafeId), inArray(cafes.status, [...VISIBLE_CAFE_STATUS]))).get(), mayReview(db, userId, cafeId)]);
  return cafe ? { canWrite, max: REVIEW_MAX, groups: tagGroups(cafe, chosen).map(([name, ids]) => ({ name, tags: ids.map((tag) => ({ tag, label: reviewTagLabel(tag) })) })) } : null;
}

const woffeeRef = (cafeId: string) => `review:${cafeId}`;

/**
 * Crée ou modifie l'avis du membre sur ce café. Exige une visite confirmée. +15 woffees au premier avis seulement
 * (clé review:<cafeId> : supprimer puis réécrire ne rapporte plus rien). Un avis masqué ou retiré le reste.
 */
export async function upsertReview(db: Db, userId: string, input: { cafeId: string; body: string; tags?: string[] }) {
  try { await visibleCafe(db, input.cafeId); } catch (e) {
    if (e instanceof NotFoundError) throw new ReviewError(404, 'Café introuvable.');
    throw e;
  }
  if (!(await mayReview(db, userId, input.cafeId))) throw new ReviewError(403, 'Pour laisser un avis, confirme d’abord une visite sur place dans ce café.');
  const body = cleanText(input.body, REVIEW_MAX);
  const tags = cleanTags(input.tags ?? []);
  const now = new Date();
  const [review] = await db.insert(reviews).values({ id: ulid(), cafeId: input.cafeId, userId, body, tags, createdAt: now, updatedAt: now })
    .onConflictDoUpdate({ target: [reviews.userId, reviews.cafeId], set: { body, tags, updatedAt: now } }).returning();
  const woffees = await credit(db, userId, WOFFEE_RULES.firstReview, 'review', woffeeRef(input.cafeId));
  return { review, woffees };
}

/** Écriture inverse des woffees de l'avis (null si rien à annuler). */
const reviewReversal = (db: Db, r: { userId: string; cafeId: string }) => reversalFor(db, r.userId, woffeeRef(r.cafeId), 'review_reversal');

/** Le membre supprime son avis ; ses woffees sont annulés. ReviewError 404 si l'avis n'est pas le sien. */
export async function deleteReview(db: Db, userId: string, reviewId: string): Promise<void> {
  const r = await db.select().from(reviews).where(and(eq(reviews.id, reviewId), eq(reviews.userId, userId))).get();
  if (!r) throw new ReviewError(404, 'Avis introuvable.');
  const reversal = await reviewReversal(db, r);
  await db.batch([
    db.delete(reviews).where(eq(reviews.id, reviewId)),
    ...(reversal ? [db.insert(woffeeLedger).values(reversal)] : []),
  ]);
}

/**
 * Avis publiés d'un café, les plus récents d'abord. Auteur : pseudo si profil public (handle pour le lien), sinon « Membre ».
 * Avec `viewerId`, les avis des membres qu'il a bloqués sont exclus : une liste ainsi filtrée ne doit jamais partir dans une réponse en cache partagé.
 */
export async function listReviews(db: Db, cafeId: string, limit = 50, viewerId?: string) {
  const rows = await db.select({
    id: reviews.id, body: reviews.body, tags: reviews.tags, createdAt: reviews.createdAt, updatedAt: reviews.updatedAt,
    handle: sql<string | null>`CASE WHEN ${user.profilePublic} = 1 THEN ${user.handle} END`,
    replyBody: reviewReplies.body, replyAt: reviewReplies.createdAt,
  }).from(reviews).innerJoin(user, eq(user.id, reviews.userId)).leftJoin(reviewReplies, eq(reviewReplies.reviewId, reviews.id))
    .where(and(eq(reviews.cafeId, cafeId), eq(reviews.status, 'published'),
      viewerId ? notInArray(reviews.userId, db.select({ id: userBlocks.blockedId }).from(userBlocks).where(eq(userBlocks.blockerId, viewerId))) : undefined))
    .orderBy(desc(reviews.createdAt)).limit(limit);
  return rows.map(({ handle, replyBody, replyAt, ...r }) => ({
    ...r, author: handle ?? 'Membre', handle, reply: replyBody ? { body: replyBody, createdAt: replyAt! } : null,
  }));
}

/** Tags des avis publiés, du plus cité au moins cité. */
export function tagCounts(db: Db, cafeId: string) {
  return db.all<{ tag: string; count: number }>(sql`SELECT t.value AS tag, COUNT(*) AS count
    FROM reviews r, json_each(r.tags) t WHERE r.cafe_id = ${cafeId} AND r.status = 'published'
    GROUP BY t.value ORDER BY count DESC, tag`);
}

/** L'avis du membre sur ce café, quel que soit son statut (pour pré-remplir le formulaire). */
export function myReview(db: Db, userId: string, cafeId: string) {
  return db.select().from(reviews).where(and(eq(reviews.userId, userId), eq(reviews.cafeId, cafeId))).get();
}

/**
 * Signalement (reporter `u:`/`a:` comme les likes). Le premier signalement d'un membre masque l'avis ;
 * le même signalement répété ne compte pas, et ne re-masque pas un avis rétabli par ops.
 * Sans compte, le signalement est gardé pour la file ops mais ne masque rien : un visiteur sans cookie est un nouveau votant
 * à chaque requête, il viderait les avis du site d'un script.
 */
export async function reportReview(db: Db, reviewId: string, reporter: string, reason?: string) {
  const r = await db.select({ status: reviews.status }).from(reviews).where(eq(reviews.id, reviewId)).get();
  if (!r || r.status === 'removed') throw new ReviewError(404, 'Avis introuvable.');
  const added = await db.insert(reviewReports).values({ reviewId, reporter, reason: reason?.trim().slice(0, 500) || null, createdAt: new Date() })
    .onConflictDoNothing().returning({ reviewId: reviewReports.reviewId });
  if (added.length && reporter.startsWith('u:')) await db.update(reviews).set({ status: 'hidden' }).where(and(eq(reviews.id, reviewId), eq(reviews.status, 'published')));
  return { reported: true };
}

/**
 * Blocage de l'auteur d'un avis : le membre ne voit plus aucun de ses avis, tout de suite, et l'avis part en file ops
 * (signalement, donc masqué pour tous le temps d'être examiné). L'auteur n'est prévenu de rien.
 */
export async function blockAuthor(db: Db, userId: string, reviewId: string) {
  const r = await db.select({ author: reviews.userId }).from(reviews).where(eq(reviews.id, reviewId)).get();
  if (!r) throw new ReviewError(404, 'Avis introuvable.');
  if (r.author === userId) throw new ReviewError(422, 'Tu ne peux pas te bloquer toi-même.');
  await reportReview(db, reviewId, `u:${userId}`, 'Membre bloqué');
  await db.insert(userBlocks).values({ blockerId: userId, blockedId: r.author, createdAt: new Date() }).onConflictDoNothing();
  await unfriend(db, userId, r.author);
  return { blocked: true };
}

/** Débloque un membre ; sans effet s'il n'était pas bloqué (aucun indice sur l'existence du compte). */
export async function unblockMember(db: Db, userId: string, blockedId: string): Promise<void> {
  await db.delete(userBlocks).where(and(eq(userBlocks.blockerId, userId), eq(userBlocks.blockedId, blockedId)));
}

/** Membres bloqués par ce membre, les plus récents d'abord. Nom : pseudo si profil public, sinon « Membre » (comme sur les avis). */
export async function listBlocked(db: Db, userId: string) {
  const rows = await db.select({
    id: userBlocks.blockedId, createdAt: userBlocks.createdAt,
    handle: sql<string | null>`CASE WHEN ${user.profilePublic} = 1 THEN ${user.handle} END`,
  }).from(userBlocks).innerJoin(user, eq(user.id, userBlocks.blockedId)).where(eq(userBlocks.blockerId, userId)).orderBy(desc(userBlocks.createdAt));
  return rows.map(({ handle, ...b }) => ({ ...b, name: handle ?? 'Membre' }));
}

/** Réponse publique unique du gérant actif du café de l'avis. */
export async function replyAsManager(db: Db, managerUserId: string, reviewId: string, rawBody: string) {
  const r = await db.select({ cafeId: reviews.cafeId, status: reviews.status }).from(reviews).where(eq(reviews.id, reviewId)).get();
  if (!r || r.status === 'removed') throw new ReviewError(404, 'Avis introuvable.');
  const manager = await db.select({ c: businessManagers.cafeId }).from(businessManagers)
    .where(and(eq(businessManagers.cafeId, r.cafeId), eq(businessManagers.userId, managerUserId), isNull(businessManagers.revokedAt))).get();
  if (!manager) throw new ReviewError(403, 'Seul le gérant de ce café peut répondre.');
  const body = cleanText(rawBody, REPLY_MAX);
  const [reply] = await db.insert(reviewReplies).values({ reviewId, cafeId: r.cafeId, managerUserId, body, createdAt: new Date() })
    .onConflictDoNothing().returning();
  if (!reply) throw new ReviewError(409, 'Tu as déjà répondu à cet avis.');
  await logAudit(db, managerUserId, 'review.reply', 'review', reviewId, { cafeId: r.cafeId });
  return reply;
}

/** File ops : avis masqués, et avis encore publiés qui ont un signalement plus récent que leur dernier rétablissement (signalés sans compte), avec leurs signalements. */
export async function listReports(db: Db) {
  const rows = await db.select({ id: reviews.id, cafeId: reviews.cafeId, userId: reviews.userId, body: reviews.body, tags: reviews.tags, status: reviews.status, updatedAt: reviews.updatedAt })
    .from(reviews).where(or(eq(reviews.status, 'hidden'), and(eq(reviews.status, 'published'), sql`EXISTS (SELECT 1 FROM review_reports rr WHERE rr.review_id = ${reviews.id}
      AND NOT EXISTS (SELECT 1 FROM audit_log a WHERE a.entity = 'review' AND a.entity_id = rr.review_id AND a.action = 'review.restore' AND a.created_at >= rr.created_at))`)))
    .orderBy(reviews.updatedAt);
  return Promise.all(rows.map(async (r) => ({
    ...r, reports: await db.select({ reporter: reviewReports.reporter, reason: reviewReports.reason, createdAt: reviewReports.createdAt })
      .from(reviewReports).where(eq(reviewReports.reviewId, r.id)),
  })));
}

/** Décision ops : restore = republier (les signalements restent, leurs auteurs ne peuvent plus re-masquer) ; remove = retirer et annuler les woffees. */
export async function decideReport(db: Db, actorId: string, reviewId: string, decision: 'restore' | 'remove') {
  if (decision !== 'restore' && decision !== 'remove') throw new ReviewError(422, `Décision invalide : ${decision} (restore, remove)`);
  const r = await db.select().from(reviews).where(eq(reviews.id, reviewId)).get();
  if (!r) throw new ReviewError(404, `Avis introuvable : ${reviewId}`);
  const status = decision === 'restore' ? 'published' : 'removed';
  const reversal = decision === 'remove' ? await reviewReversal(db, r) : null;
  await db.batch([
    db.update(reviews).set({ status }).where(eq(reviews.id, reviewId)),
    ...(reversal ? [db.insert(woffeeLedger).values(reversal)] : []),
  ]);
  await logAudit(db, actorId, `review.${decision}`, 'review', reviewId, { from: r.status, to: status, cafeId: r.cafeId, woffees: reversal?.amount ?? 0 });
  return { id: reviewId, status };
}

/** Avis publiés d'un membre (profil public), avec le café, les plus récents d'abord. */
export function memberReviews(db: Db, userId: string, limit = 50) {
  return db.select({ id: reviews.id, body: reviews.body, tags: reviews.tags, createdAt: reviews.createdAt, cafeName: cafes.name, cafeSlug: cafes.slug, citySlug: cities.slug })
    .from(reviews).innerJoin(cafes, eq(cafes.id, reviews.cafeId)).innerJoin(cities, eq(cities.id, cafes.cityId))
    .where(and(eq(reviews.userId, userId), eq(reviews.status, 'published'))).orderBy(desc(reviews.createdAt)).limit(limit);
}
