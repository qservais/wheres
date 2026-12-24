// Gestes sur une fiche, communs aux scripts d'exploitation (scripts/ops/) et à l'espace de gestion.
import { and, eq, ne, or, sql } from 'drizzle-orm';
import type { Db } from '../db/client';
import { cafeMedia, cafes, CAFE_STATUS, collectionItems, collections } from '../db/schema';
import { logAudit, OPS_ACTOR } from './audit';
import { LISTED_STATUS, ogKey, PHOTO_WIDTHS, variantKey } from './cafes';
import { haversineMeters } from '../lib/geo';

type CafeStatus = (typeof CAFE_STATUS)[number];
type Cafe = typeof cafes.$inferSelect;

/** `web` : la même erreur dite pour l'espace de gestion, sans option de ligne de commande. */
export class OpsError extends Error {
  constructor(message: string, public web = message) { super(message); }
}

/** Café par id ou par slug (unique tant qu'il n'y a qu'une ville). */
export async function resolveCafe(db: Db, ref: string): Promise<Cafe> {
  const rows = await db.select().from(cafes).where(or(eq(cafes.id, ref), eq(cafes.slug, ref)));
  if (rows.length === 0) throw new OpsError(`Café introuvable : ${ref}`);
  if (rows.length > 1) throw new OpsError(`Slug ambigu (${rows.length} cafés) : utilise l'id`);
  return rows[0];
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

export const normalizeName = (s: string) => s.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase().replace(/[^a-z0-9]/g, '');

/** Doublon probable : même nom normalisé, même ville, à moins de 50 m. */
export async function findDuplicates(db: Db, cafe: Cafe): Promise<Cafe[]> {
  const others = await db.select().from(cafes).where(and(eq(cafes.cityId, cafe.cityId), ne(cafes.id, cafe.id)));
  return others.filter((o) => normalizeName(o.name) === normalizeName(cafe.name) && haversineMeters(o, cafe) < 50);
}

/** Tous les fichiers publics d'une photo : la photo, ses tailles et l'image de partage. */
export const mediaFiles = (r2Key: string) => [r2Key, ogKey(r2Key), ...PHOTO_WIDTHS.map((w) => variantKey(r2Key, w))];

/** Retrait d'une photo : statut removed en base, objet supprimé de R2. */
export async function removeMedia(db: Db, bucket: R2Bucket, mediaId: string, actor = OPS_ACTOR): Promise<void> {
  const [media] = await db.select().from(cafeMedia).where(eq(cafeMedia.id, mediaId));
  if (!media) throw new OpsError(`Média introuvable : ${mediaId}`);
  await bucket.delete(mediaFiles(media.r2Key));
  await db.update(cafeMedia).set({ status: 'removed' }).where(eq(cafeMedia.id, mediaId));
  await logAudit(db, actor, 'media.remove', 'cafe_media', mediaId, { cafeId: media.cafeId, r2Key: media.r2Key });
}
