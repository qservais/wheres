// Collection personnelle : favoris, visites, progression par ville.
// Règles : position jamais stockée ni loggée ; une visite par café et par jour (fusion) ; notes privées.
import { and, count, countDistinct, desc, eq, inArray } from 'drizzle-orm';
import type { Db } from '../db/client';
import { cafes, cities, collectionItems, collections, countries, favorites, visits, woffeeLedger } from '../db/schema';
import { haversineMeters } from '../lib/geo';
import { ulid } from '../lib/id';
import { awardVisit, reversalFor } from './woffees';

export type Visit = typeof visits.$inferSelect;
export interface Position { lat: number; lon: number; accuracy: number }

export const VISIT_RADIUS_M = 150;
export const MAX_ACCURACY_M = 150;
export const VISIBLE_CAFE_STATUS = ['published', 'temp_closed', 'closed'] as const;
export const PHOTO_MAX_BYTES = 8 * 1024 * 1024;
export const NOTE_MAX = 2000;

export class NotFoundError extends Error {}

export async function visibleCafe(db: Db, cafeId: string) {
  const c = await db.select({ id: cafes.id, lat: cafes.lat, lon: cafes.lon }).from(cafes)
    .where(and(eq(cafes.id, cafeId), inArray(cafes.status, [...VISIBLE_CAFE_STATUS]))).get();
  if (!c) throw new NotFoundError('café introuvable');
  return c;
}

/** confirmed si position précise (accuracy ≤ 150 m) à ≤ 150 m de NOS coordonnées. */
export function confirmationFor(cafe: { lat: number; lon: number }, position?: Position | null): Visit['confirmation'] {
  if (!position || ![position.lat, position.lon, position.accuracy].every(Number.isFinite)) return 'declared';
  if (position.accuracy > MAX_ACCURACY_M) return 'declared';
  return haversineMeters(cafe, position) <= VISIT_RADIUS_M ? 'confirmed' : 'declared';
}

/** Ajoute ou retire un favori. Renvoie le nouvel état. */
export async function toggleFavorite(db: Db, userId: string, cafeId: string): Promise<boolean> {
  await visibleCafe(db, cafeId);
  const del = await db.delete(favorites).where(and(eq(favorites.userId, userId), eq(favorites.cafeId, cafeId))).returning();
  if (del.length) return false;
  await db.insert(favorites).values({ userId, cafeId, createdAt: new Date() }).onConflictDoNothing();
  return true;
}

export interface VisitInput {
  cafeId: string;
  visitedOn: string; // AAAA-MM-JJ
  notePrivate?: string | null;
  photoR2Key?: string | null;
  position?: Position | null;
}

/**
 * Consigne une visite. `position` sert uniquement au calcul de `confirmation`, puis est jetée.
 * Une seule visite par café et par jour : un doublon est fusionné (confirmation conservée, note/photo complétées).
 */
export async function addVisit(db: Db, userId: string, input: VisitInput): Promise<Visit & { woffees: number }> {
  const cafe = await visibleCafe(db, input.cafeId);
  const confirmation = confirmationFor(cafe, input.position);
  const note = input.notePrivate?.trim().slice(0, NOTE_MAX) || null;
  const sameDay = () => db.select().from(visits)
    .where(and(eq(visits.userId, userId), eq(visits.cafeId, input.cafeId), eq(visits.visitedOn, input.visitedOn))).get();

  let v: Visit;
  let same = await sameDay();
  if (!same) {
    // L'index unique (user, café, jour) départage deux requêtes simultanées : la perdante fusionne.
    [v] = await db.insert(visits).values({
      id: ulid(), userId, cafeId: input.cafeId, visitedOn: input.visitedOn, confirmation,
      notePrivate: note, photoR2Key: input.photoR2Key ?? null, createdAt: new Date(),
    }).onConflictDoNothing().returning();
    if (!v) same = await sameDay();
  }
  if (same) {
    [v] = await db.update(visits).set({
      confirmation: same.confirmation === 'confirmed' ? 'confirmed' : confirmation,
      notePrivate: note ?? same.notePrivate,
      photoR2Key: input.photoR2Key ?? same.photoR2Key,
    }).where(eq(visits.id, same.id)).returning();
  }
  return { ...v!, woffees: await awardVisit(db, userId, v!) };
}

/** Supprime une visite du membre et annule ses woffees (écriture inverse). Renvoie la clé R2 de la photo à effacer. */
export async function deleteVisit(db: Db, userId: string, visitId: string): Promise<{ photoR2Key: string | null }> {
  const v = await db.select().from(visits).where(and(eq(visits.id, visitId), eq(visits.userId, userId))).get();
  if (!v) throw new NotFoundError('visite introuvable');
  const reversal = await reversalFor(db, userId, visitId);
  await db.batch([
    db.delete(visits).where(eq(visits.id, visitId)),
    ...(reversal ? [db.insert(woffeeLedger).values(reversal)] : []),
  ]);
  return { photoR2Key: v.photoR2Key };
}

const placeCols = {
  cafeId: cafes.id, cafeName: cafes.name, cafeSlug: cafes.slug, cafeAddress: cafes.address, cafeStatus: cafes.status,
  citySlug: cities.slug, cityName: cities.nameFr, countrySlug: countries.slug, countryName: countries.nameFr,
};

/** Historique complet de l'utilisateur (le sien uniquement : contient ses notes privées). */
export function listVisits(db: Db, userId: string) {
  return db.select({
    id: visits.id, visitedOn: visits.visitedOn, confirmation: visits.confirmation,
    notePrivate: visits.notePrivate, photoR2Key: visits.photoR2Key, ...placeCols,
  }).from(visits)
    .innerJoin(cafes, eq(cafes.id, visits.cafeId))
    .innerJoin(cities, eq(cities.id, cafes.cityId))
    .innerJoin(countries, eq(countries.id, cities.countryId))
    .where(eq(visits.userId, userId))
    .orderBy(desc(visits.visitedOn), desc(visits.createdAt));
}

export function listFavorites(db: Db, userId: string) {
  return db.select({ createdAt: favorites.createdAt, ...placeCols }).from(favorites)
    .innerJoin(cafes, eq(cafes.id, favorites.cafeId))
    .innerJoin(cities, eq(cities.id, cafes.cityId))
    .innerJoin(countries, eq(countries.id, cities.countryId))
    .where(and(eq(favorites.userId, userId), inArray(cafes.status, [...VISIBLE_CAFE_STATUS])))
    .orderBy(desc(favorites.createdAt));
}

/** État d'un café pour l'utilisateur (boutons de la fiche). */
export async function cafeUserState(db: Db, userId: string, cafeId: string) {
  const [fav, vis] = await Promise.all([
    db.select({ n: count() }).from(favorites).where(and(eq(favorites.userId, userId), eq(favorites.cafeId, cafeId))).get(),
    db.select({ n: count() }).from(visits).where(and(eq(visits.userId, userId), eq(visits.cafeId, cafeId))).get(),
  ]);
  return { favorite: (fav?.n ?? 0) > 0, visits: vis?.n ?? 0 };
}

/** Cafés de la liste de référence courante d'une ville (vide si aucune). */
export async function cityReferenceCafeIds(db: Db, cityId: string): Promise<string[]> {
  const col = await db.select({ id: collections.id, version: collections.version }).from(collections)
    .where(and(eq(collections.kind, 'city_reference'), eq(collections.cityId, cityId))).get();
  if (!col) return [];
  const rows = await db.select({ cafeId: collectionItems.cafeId }).from(collectionItems)
    .where(and(eq(collectionItems.collectionId, col.id), eq(collectionItems.version, col.version)));
  return rows.map((r) => r.cafeId);
}

/**
 * Progression « Liège 7/12 » : cafés distincts visités parmi la liste de référence courante de la ville.
 * null si la ville n'existe pas ou n'a pas de liste de référence.
 */
export async function cityProgress(db: Db, userId: string, citySlug: string): Promise<{ visited: number; total: number } | null> {
  const city = await db.select({ id: cities.id }).from(cities).where(eq(cities.slug, citySlug)).get();
  if (!city) return null;
  const ids = await cityReferenceCafeIds(db, city.id);
  if (!ids.length) return null;
  const r = await db.select({ n: countDistinct(visits.cafeId) }).from(visits)
    .where(and(eq(visits.userId, userId), inArray(visits.cafeId, ids))).get();
  return { visited: r?.n ?? 0, total: ids.length };
}

// ── Photo de visite ──────────────────────────────────────────────────────────

const SIGNATURES: [string, (b: Uint8Array) => boolean][] = [
  ['image/jpeg', (b) => b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff],
  ['image/png', (b) => b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4e && b[3] === 0x47],
  ['image/webp', (b) => ascii(b, 0, 4) === 'RIFF' && ascii(b, 8, 12) === 'WEBP'],
  ['image/heic', (b) => ascii(b, 4, 8) === 'ftyp' && /^(heic|heix|hevc|heim|heis|mif1|msf1)$/.test(ascii(b, 8, 12))],
];
const ascii = (b: Uint8Array, s: number, e: number) => String.fromCharCode(...b.slice(s, e));

/** Type réel (octets magiques) d'une photo acceptée, ou null (→ 422). Le type déclaré par le client est ignoré. */
export async function sniffPhoto(file: File): Promise<string | null> {
  if (file.size === 0 || file.size > PHOTO_MAX_BYTES) return null;
  const head = new Uint8Array(await file.slice(0, 16).arrayBuffer());
  return SIGNATURES.find(([, ok]) => ok(head))?.[0] ?? null;
}

/** Stocke la photo (privée) sous visits/{userId}/{ulid}. */
export async function storeVisitPhoto(bucket: R2Bucket, userId: string, file: File, contentType: string): Promise<string> {
  const key = `visits/${userId}/${ulid()}`;
  await bucket.put(key, await file.arrayBuffer(), { httpMetadata: { contentType } });
  return key;
}
