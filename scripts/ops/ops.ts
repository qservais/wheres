// Logique des scripts ops (testée en intégration). Chaque mutation écrit audit_log avec actor_id = 'claude-ops'.
import { and, eq, inArray, ne, or, sql } from 'drizzle-orm';
import type { Db } from '../../src/db/client';
import { cafeGroupMembers, cafeGroups, cafeMedia, cafes, CAFE_STATUS, cities, collectionItems, collections, OFFER_STATUS, offers, placeLinks, reviews, user, USER_ROLE } from '../../src/db/schema';
import { ulid } from '../../src/lib/id';
import { deleteAccount } from '../../src/domain/account';
import { logAudit, OPS_ACTOR } from '../../src/domain/audit';
import { LISTED_STATUS, PHOTO_WIDTHS, ogKey, variantKey } from '../../src/domain/cafes';
import type { PlaceCandidate, PlaceProvider } from '../../src/providers/place-provider';

type CafeStatus = (typeof CAFE_STATUS)[number];
type Role = (typeof USER_ROLE)[number];
type Cafe = typeof cafes.$inferSelect;

export class OpsError extends Error {}

/** Café par id ou par slug (unique tant qu'il n'y a qu'une ville). */
export async function resolveCafe(db: Db, ref: string): Promise<Cafe> {
  const rows = await db.select().from(cafes).where(or(eq(cafes.id, ref), eq(cafes.slug, ref)));
  if (rows.length === 0) throw new OpsError(`Café introuvable : ${ref}`);
  if (rows.length > 1) throw new OpsError(`Slug ambigu (${rows.length} cafés) : utilise l'id`);
  return rows[0];
}

export const normalizeName = (s: string) => s.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase().replace(/[^a-z0-9]/g, '');

function meters(a: { lat: number; lon: number }, b: { lat: number; lon: number }) {
  const r = Math.PI / 180;
  const h = Math.sin(((b.lat - a.lat) * r) / 2) ** 2 + Math.cos(a.lat * r) * Math.cos(b.lat * r) * Math.sin(((b.lon - a.lon) * r) / 2) ** 2;
  return 2 * 6_371_000 * Math.asin(Math.sqrt(h));
}

/** Doublon probable : même nom normalisé, même ville, à moins de 50 m. */
export async function findDuplicates(db: Db, cafe: Cafe): Promise<Cafe[]> {
  const others = await db.select().from(cafes).where(and(eq(cafes.cityId, cafe.cityId), ne(cafes.id, cafe.id)));
  return others.filter((o) => normalizeName(o.name) === normalizeName(cafe.name) && meters(o, cafe) < 50);
}

/** Écritures d'un changement de statut, à passer dans un seul `db.batch` : la fiche, puis la sélection de référence de la ville, qui suit le statut (le passeport compte les mêmes cafés que le guide, sinon « 3 / 38 » pour 37 cafés listés). */
export function statusWrites(db: Db, cafe: Pick<Cafe, 'id' | 'cityId' | 'guidePublishedAt'>, status: CafeStatus, now = new Date()) {
  // Première publication réelle (badge « Nouveau ! ») : posée une fois, jamais réécrite par une republication.
  const guidePublishedAt = cafe.guidePublishedAt ?? (status === 'published' ? now : null);
  const sel = and(eq(collections.kind, 'city_reference'), eq(collections.cityId, cafe.cityId));
  const selection = (LISTED_STATUS as readonly string[]).includes(status)
    ? db.insert(collectionItems).select(db.select({ collectionId: collections.id, version: collections.version, cafeId: sql<string>`${cafe.id}`.as('cafe_id') }).from(collections).where(sel)).onConflictDoNothing()
    : db.delete(collectionItems).where(and(eq(collectionItems.cafeId, cafe.id), sql`(${collectionItems.collectionId}, ${collectionItems.version}) IN (SELECT id, version FROM collections WHERE kind = 'city_reference' AND city_id = ${cafe.cityId})`));
  return { guidePublishedAt, writes: [db.update(cafes).set({ status, guidePublishedAt, updatedAt: now }).where(eq(cafes.id, cafe.id)), selection] as const };
}

export async function setCafeStatus(db: Db, ref: string, status: CafeStatus): Promise<Cafe> {
  if (!CAFE_STATUS.includes(status)) throw new OpsError(`Statut invalide : ${status} (${CAFE_STATUS.join(', ')})`);
  const cafe = await resolveCafe(db, ref);
  const { guidePublishedAt, writes } = statusWrites(db, cafe, status);
  await db.batch([...writes]);
  await logAudit(db, OPS_ACTOR, 'cafe.set_status', 'cafe', cafe.id, { from: cafe.status, to: status });
  return { ...cafe, status, guidePublishedAt };
}

/** Quartier d'un ou plusieurs cafés, tout ou rien. Rejouable : un café déjà au bon endroit n'est ni réécrit ni journalisé. Retour arrière : la même commande avec le `from` du journal. */
export async function setQuartier(db: Db, refs: string[], quartier: string, { create = false } = {}): Promise<{ slug: string; from: string | null; to: string }[]> {
  if (!refs.length) throw new OpsError('--cafes est requis');
  const list = await Promise.all(refs.map((r) => resolveCafe(db, r)));
  // Le nom du quartier fait la page et le sticker : une faute de frappe en créerait un nouveau.
  if (!create && !(await db.select({ id: cafes.id }).from(cafes).where(eq(cafes.quartier, quartier)).limit(1)).length) throw new OpsError(`Quartier inconnu : ${quartier} (--new pour le créer)`);
  const moved = list.filter((c) => c.quartier !== quartier);
  if (moved.length) await db.update(cafes).set({ quartier, updatedAt: new Date() }).where(inArray(cafes.id, moved.map((c) => c.id)));
  for (const c of moved) await logAudit(db, OPS_ACTOR, 'cafe.set_quartier', 'cafe', c.id, { from: c.quartier, to: quartier });
  return moved.map((c) => ({ slug: c.slug, from: c.quartier, to: quartier }));
}

// ── Badges éditoriaux ────────────────────────────────────────────────────────

/** « Institution » : décision éditoriale manuelle, raison interne obligatoire (jamais affichée), journalisée. */
export async function setInstitution(db: Db, ref: string, on: boolean, reason: string): Promise<Cafe> {
  if (!reason.trim()) throw new OpsError('--reason est requis');
  const cafe = await resolveCafe(db, ref);
  const now = new Date();
  const set = on ? { institutionAt: cafe.institutionAt ?? now, institutionReason: reason.trim() } : { institutionAt: null, institutionReason: null };
  await db.update(cafes).set({ ...set, updatedAt: now }).where(eq(cafes.id, cafe.id));
  await logAudit(db, OPS_ACTOR, on ? 'cafe.institution_set' : 'cafe.institution_unset', 'cafe', cafe.id, { reason: reason.trim() });
  return { ...cafe, ...set };
}

/** Retire (ou rend) le badge calculé « Chouchou du coin » d'un café, sans toucher aux visites ni aux « j'aime ». */
export async function suppressPopular(db: Db, ref: string, suppress: boolean, reason: string): Promise<Cafe> {
  if (!reason.trim()) throw new OpsError('--reason est requis');
  const cafe = await resolveCafe(db, ref);
  const now = new Date();
  const popularSuppressedAt = suppress ? cafe.popularSuppressedAt ?? now : null;
  await db.update(cafes).set({ popularSuppressedAt, updatedAt: now }).where(eq(cafes.id, cafe.id));
  await logAudit(db, OPS_ACTOR, suppress ? 'cafe.popular_suppress' : 'cafe.popular_restore', 'cafe', cafe.id, { reason: reason.trim() });
  return { ...cafe, popularSuppressedAt };
}

export async function publishCafe(db: Db, ref: string, { force = false } = {}): Promise<Cafe> {
  const cafe = await resolveCafe(db, ref);
  const dups = await findDuplicates(db, cafe);
  if (dups.length && !force) throw new OpsError(`Doublon probable : ${dups.map((d) => `${d.slug} (${d.id})`).join(', ')}. Relancer avec --force si c'est voulu.`);
  return setCafeStatus(db, cafe.id, 'published');
}

/** Retrait d'une photo : statut removed en base, objet supprimé de R2. */
export async function removeMedia(db: Db, bucket: R2Bucket, mediaId: string): Promise<void> {
  const [media] = await db.select().from(cafeMedia).where(eq(cafeMedia.id, mediaId));
  if (!media) throw new OpsError(`Média introuvable : ${mediaId}`);
  await bucket.delete([media.r2Key, ogKey(media.r2Key), ...PHOTO_WIDTHS.map((w) => variantKey(media.r2Key, w))]);
  await db.update(cafeMedia).set({ status: 'removed' }).where(eq(cafeMedia.id, mediaId));
  await logAudit(db, OPS_ACTOR, 'media.remove', 'cafe_media', mediaId, { cafeId: media.cafeId, r2Key: media.r2Key });
}

/** Candidats Google pour un café. N'écrit rien (hors compteur api_usage du provider). */
export async function matchPlace(db: Db, provider: PlaceProvider, ref: string): Promise<{ cafe: Cafe; candidates: PlaceCandidate[] }> {
  const cafe = await resolveCafe(db, ref);
  const [city] = await db.select({ name: cities.nameFr }).from(cities).where(eq(cities.id, cafe.cityId));
  const candidates = await provider.searchCandidates({ name: cafe.name, address: cafe.address, city: city?.name ?? '' });
  return { cafe, candidates };
}

/** Validation humaine d'un rapprochement : seul le place_id est stocké, avec ses dates. */
export async function confirmPlace(db: Db, ref: string, placeId: string): Promise<void> {
  if (!/^[A-Za-z0-9_-]{10,}$/.test(placeId)) throw new OpsError(`Place ID invalide : ${placeId}`);
  const cafe = await resolveCafe(db, ref);
  const now = new Date();
  await db.insert(placeLinks).values({ cafeId: cafe.id, placeId, matchStatus: 'confirmed', matchedAt: now, checkedAt: now })
    .onConflictDoUpdate({ target: placeLinks.cafeId, set: { placeId, matchStatus: 'confirmed', matchedAt: now, checkedAt: now } });
  await logAudit(db, OPS_ACTOR, 'place.confirm', 'place_link', cafe.id, { placeId });
}

export async function setRole(db: Db, email: string, role: Role): Promise<void> {
  if (!USER_ROLE.includes(role)) throw new OpsError(`Rôle invalide : ${role} (${USER_ROLE.join(', ')})`);
  const [u] = await db.select({ id: user.id, role: user.role }).from(user).where(eq(user.email, email.trim().toLowerCase()));
  if (!u) throw new OpsError(`Aucun compte pour ${email}`);
  await db.update(user).set({ role, updatedAt: new Date() }).where(eq(user.id, u.id));
  await logAudit(db, OPS_ACTOR, 'user.set_role', 'user', u.id, { from: u.role, to: role });
}

/**
 * Exclusion d'un compte abusif (e-mail ou id) : ses avis sont retirés avec le compte (cascade de deleteAccount), comme le reste de ses données.
 * Raison interne obligatoire, journalisée sans l'adresse e-mail.
 */
export async function excludeMember(db: Db, bucket: R2Bucket, ref: string, reason: string) {
  if (!reason.trim()) throw new OpsError('--reason est requis');
  const [u] = await db.select({ id: user.id, role: user.role }).from(user).where(or(eq(user.id, ref), eq(user.email, ref.trim().toLowerCase())));
  if (!u) throw new OpsError(`Aucun compte pour ${ref}`);
  if (u.role !== 'user') throw new OpsError(`Compte ${u.role} : retire d'abord son rôle (set-role)`);
  const removed = await db.select({ id: reviews.id }).from(reviews).where(eq(reviews.userId, u.id));
  // shortcut: rien n'empêche la même adresse de se réinscrire (il faudrait une table d'adresses exclues, hachées, consultée à l'inscription dans src/auth) ; à ajouter au premier récidiviste.
  await deleteAccount(db, bucket, u.id);
  await logAudit(db, OPS_ACTOR, 'user.exclude', 'user', u.id, { reason: reason.trim(), reviews: removed.length });
  return { id: u.id, reviews: removed.length };
}

// ── Boutique ─────────────────────────────────────────────────────────────────

export interface OfferInput { cafe: string; title: string; description?: string; cost: string; stock: string; starts?: string; ends?: string; status?: string }

const intArg = (v: string, name: string, min: number) => {
  const n = Number(v);
  if (!Number.isInteger(n) || n < min) throw new OpsError(`--${name} doit être un entier ≥ ${min}`);
  return n;
};
const dateArg = (v: string | undefined, name: string) => {
  if (!v) return null;
  const d = new Date(v);
  if (Number.isNaN(d.getTime())) throw new OpsError(`--${name} : date invalide (ISO, ex. 2027-01-15)`);
  return d;
};

export async function createOffer(db: Db, input: OfferInput) {
  const cafe = await resolveCafe(db, input.cafe);
  const status = (input.status ?? 'active') as (typeof OFFER_STATUS)[number];
  if (!OFFER_STATUS.includes(status)) throw new OpsError(`Statut invalide : ${status} (${OFFER_STATUS.join(', ')})`);
  if (!input.title.trim()) throw new OpsError('--title est requis');
  const [startsAt, endsAt] = [dateArg(input.starts, 'starts'), dateArg(input.ends, 'ends')];
  if (startsAt && endsAt && endsAt <= startsAt) throw new OpsError('--ends doit suivre --starts');
  const [offer] = await db.insert(offers).values({
    id: ulid(), cafeId: cafe.id, title: input.title.trim(), description: input.description?.trim() || null,
    cost: intArg(input.cost, 'cost', 1), stock: intArg(input.stock, 'stock', 0), startsAt, endsAt, status,
  }).returning();
  await logAudit(db, OPS_ACTOR, 'offer.create', 'offer', offer.id, { cafeId: cafe.id, cost: offer.cost, stock: offer.stock });
  return offer;
}

/** Corrige le texte d'une offre, ou l'arrête (`archived` : les bons déjà échangés restent valables) ; ni prix, ni stock, ni dates : ils engagent ces bons. */
export async function updateOffer(db: Db, id: string, change: { title?: string; description?: string; status?: string }) {
  const status = change.status as (typeof OFFER_STATUS)[number] | undefined;
  if (status && !OFFER_STATUS.includes(status)) throw new OpsError(`Statut invalide : ${status} (${OFFER_STATUS.join(', ')})`);
  const [from] = await db.select({ title: offers.title, description: offers.description, status: offers.status }).from(offers).where(eq(offers.id, id));
  if (!from) throw new OpsError(`Offre introuvable : ${id}`);
  const to = { title: change.title?.trim() || from.title, description: change.description?.trim() || from.description, status: status ?? from.status };
  await db.update(offers).set(to).where(eq(offers.id, id));
  await logAudit(db, OPS_ACTOR, 'offer.update', 'offer', id, { from, to });
  return { id, ...to };
}

/** Toutes les offres (ou d'un statut), avec le nombre d'échanges et de codes utilisés. */
export function listOffers(db: Db, status?: string) {
  return db.select({
    id: offers.id, cafeId: offers.cafeId, cafe: cafes.name, title: offers.title, cost: offers.cost, stock: offers.stock,
    startsAt: offers.startsAt, endsAt: offers.endsAt, status: offers.status,
    redeemed: sql<number>`(SELECT COUNT(*) FROM redemptions r WHERE r.offer_id = ${offers.id})`,
    used: sql<number>`(SELECT COUNT(*) FROM redemptions r WHERE r.offer_id = ${offers.id} AND r.used_at IS NOT NULL)`,
  }).from(offers).innerJoin(cafes, eq(cafes.id, offers.cafeId))
    .where(status ? eq(offers.status, status as (typeof OFFER_STATUS)[number]) : undefined);
}

/**
 * Regroupe des adresses sous une même enseigne (affichage seulement), ou les en retire (`group` null).
 * Décision manuelle : jamais heuristique, jamais entre deux villes. Rejouable.
 */
export async function setCafeGroup(db: Db, refs: string[], group: { slug: string; name?: string } | null) {
  if (!refs.length) throw new OpsError('--cafes est requis');
  const list = await Promise.all(refs.map((r) => resolveCafe(db, r)));
  const ids = [...new Set(list.map((c) => c.id))];
  if (!group) {
    await db.delete(cafeGroupMembers).where(inArray(cafeGroupMembers.cafeId, ids));
    await db.delete(cafeGroups).where(sql`${cafeGroups.id} NOT IN (SELECT ${cafeGroupMembers.groupId} FROM ${cafeGroupMembers})`);
    for (const id of ids) await logAudit(db, OPS_ACTOR, 'cafe.group_clear', 'cafe', id, {});
    return { cleared: ids };
  }
  const cityIds = new Set(list.map((c) => c.cityId));
  if (cityIds.size > 1) throw new OpsError('Cafés de villes différentes : une enseigne se groupe ville par ville');
  if (!/^[a-z0-9]+(-[a-z0-9]+)*$/.test(group.slug)) throw new OpsError(`Slug invalide : ${group.slug}`);
  const [cityId] = cityIds;
  const id = `${cityId}:${group.slug}`;
  const existing = await db.select().from(cafeGroups).where(eq(cafeGroups.id, id)).get();
  const name = group.name?.trim() || existing?.name;
  if (!name) throw new OpsError('--name est requis pour une nouvelle enseigne');
  if (existing) await db.update(cafeGroups).set({ name }).where(eq(cafeGroups.id, id));
  else await db.insert(cafeGroups).values({ id, cityId, slug: group.slug, name, createdAt: new Date() });
  await db.insert(cafeGroupMembers).values(ids.map((cafeId) => ({ cafeId, groupId: id })))
    .onConflictDoUpdate({ target: cafeGroupMembers.cafeId, set: { groupId: id } });
  for (const cafeId of ids) await logAudit(db, OPS_ACTOR, 'cafe.group_set', 'cafe', cafeId, { group: id });
  const members = await db.select({ cafeId: cafeGroupMembers.cafeId }).from(cafeGroupMembers).where(eq(cafeGroupMembers.groupId, id));
  return { id, name, members: members.map((m) => m.cafeId) };
}
