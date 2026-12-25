// Gestes sur une fiche, communs aux scripts d'exploitation (scripts/ops/) et à l'espace de gestion.
import { and, eq, ne, or, sql } from 'drizzle-orm';
import type { Db } from '../db/client';
import { cafes, CAFE_STATUS, collectionItems, collections } from '../db/schema';
import { LISTED_STATUS } from './cafes';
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

/** « œ » et « æ » ne se décomposent pas tout seuls. */
export const ligatures = (s: string) => s.replace(/œ/g, 'oe').replace(/Œ/g, 'OE').replace(/æ/g, 'ae').replace(/Æ/g, 'AE');
export const normalizeName = (s: string) => ligatures(s).normalize('NFD').replace(/\p{M}/gu, '').toLowerCase().replace(/[^a-z0-9]/g, '');

/** Doublon probable : même nom normalisé, même ville, à moins de 50 m. */
export async function findDuplicates(db: Db, cafe: Cafe): Promise<Cafe[]> {
  const others = await db.select().from(cafes).where(and(eq(cafes.cityId, cafe.cityId), ne(cafes.id, cafe.id)));
  return others.filter((o) => normalizeName(o.name) === normalizeName(cafe.name) && haversineMeters(o, cafe) < 50);
}

/** Original d'une photo importée (`scripts/photos/`), jamais servi : le site ne lit que `cafes/`. */
export const originalKey = (r2Key: string) => r2Key.replace(/^cafes\//, 'originals/').replace(/\.webp$/, '');
/** Efface tout ce qui porte le nom d'une photo : elle, ses tailles, ses images de partage (une par cadrage) et son original. */
export async function deletePhoto(bucket: R2Bucket, r2Key: string) {
  const { objects } = await bucket.list({ prefix: `${r2Key.replace(/\.webp$/, '')}.` });
  await bucket.delete([...objects.map((o) => o.key), r2Key, originalKey(r2Key)]);
}
