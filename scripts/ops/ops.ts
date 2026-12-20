// Logique des scripts ops (testée en intégration). Chaque mutation écrit audit_log avec actor_id = 'claude-ops'.
import { and, eq, ne, or } from 'drizzle-orm';
import type { Db } from '../../src/db/client';
import { cafeMedia, cafes, CAFE_STATUS, cities, placeLinks, user, USER_ROLE } from '../../src/db/schema';
import { logAudit, OPS_ACTOR } from '../../src/domain/audit';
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

export async function setCafeStatus(db: Db, ref: string, status: CafeStatus): Promise<Cafe> {
  if (!CAFE_STATUS.includes(status)) throw new OpsError(`Statut invalide : ${status} (${CAFE_STATUS.join(', ')})`);
  const cafe = await resolveCafe(db, ref);
  await db.update(cafes).set({ status, updatedAt: new Date() }).where(eq(cafes.id, cafe.id));
  await logAudit(db, OPS_ACTOR, 'cafe.set_status', 'cafe', cafe.id, { from: cafe.status, to: status });
  return { ...cafe, status };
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
  await bucket.delete(media.r2Key);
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
