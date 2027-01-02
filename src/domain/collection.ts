// Collection personnelle : favoris, visites, progression par ville.
// Règles : position jamais stockée ni loggée ; une visite par café et par jour (fusion) ; notes privées.
import { and, count, countDistinct, desc, eq, inArray, isNotNull, isNull, ne, or, sql } from 'drizzle-orm';
import { type Db } from '../db/client';
import { cafes, cities, collectionItems, collections, countries, favoriteAdds, favorites, VISIT_DRINK, visits, woffeeLedger } from '../db/schema';
import { cafeStatuses, isVisited } from '../lib/cafe-status';
import { haversineMeters, MAX_ACCURACY_M, VISIT_RADIUS_M } from '../lib/geo';
import { ulid } from '../lib/id';
import { local } from '../lib/open-status';
import { REBONJOUR_GAP_MS } from '../lib/rebonjour';
import { evaluateBadges } from './badges';
import { jourDuCafe } from './cafes';
import { stripGps } from '../lib/strip-gps';
import { awardVisit, creditDeclared, reversalFor } from './woffees';

export type Visit = typeof visits.$inferSelect;
export interface Position { lat: number; lon: number; accuracy: number }

export { MAX_ACCURACY_M, VISIT_RADIUS_M };
export const VISIBLE_CAFE_STATUS = ['published', 'temp_closed', 'closed'] as const;
export const PHOTO_MAX_BYTES = 8 * 1024 * 1024;
export const NOTE_MAX = 2000;

export class NotFoundError extends Error {}
export class InvalidVisitError extends Error {}

export type Drink = (typeof VISIT_DRINK)[number];
/** « Qu'as-tu pris ? » : libellés des pastilles, dans l'ordre d'affichage. */
export const DRINKS: Record<Drink, string> = {
  espresso: 'Espresso', filtre: 'Café filtre', cappuccino: 'Cappuccino', 'flat-white': 'Flat white', latte: 'Latte', matcha: 'Matcha', chai: 'Chai', the: 'Thé', autre: 'Autre',
};
export const isDrink = (v: string): v is Drink => Object.hasOwn(DRINKS, v);

export async function visibleCafe(db: Db, cafeId: string) {
  const c = await db.select({ id: cafes.id, lat: cafes.lat, lon: cafes.lon, status: cafes.status }).from(cafes)
    .where(and(eq(cafes.id, cafeId), inArray(cafes.status, [...VISIBLE_CAFE_STATUS]))).get();
  if (!c) throw new NotFoundError('café introuvable');
  return c;
}

/** Lecture de position plausible : trois nombres, sur le globe, précision positive. */
export const isPosition = (p: Position) => [p.lat, p.lon, p.accuracy].every(Number.isFinite) && Math.abs(p.lat) <= 90 && Math.abs(p.lon) <= 180 && p.accuracy >= 0;

/** confirmed si position précise (accuracy ≤ 150 m) à ≤ 150 m de NOS coordonnées. */
export function confirmationFor(cafe: { lat: number; lon: number }, position?: Position | null): Visit['confirmation'] {
  if (!position || !isPosition(position)) return 'declared';
  if (position.accuracy > MAX_ACCURACY_M) return 'declared';
  return haversineMeters(cafe, position) <= VISIT_RADIUS_M ? 'confirmed' : 'declared';
}

/** Ajoute ou retire un favori. Renvoie le nouvel état. */
export async function toggleFavorite(db: Db, userId: string, cafeId: string): Promise<boolean> {
  await visibleCafe(db, cafeId);
  const del = await db.delete(favorites).where(and(eq(favorites.userId, userId), eq(favorites.cafeId, cafeId))).returning();
  if (del.length) return false;
  const now = new Date();
  await db.batch([
    db.insert(favorites).values({ userId, cafeId, createdAt: now }).onConflictDoNothing(),
    db.insert(favoriteAdds).values({ userId, cafeId, firstAddedAt: now }).onConflictDoNothing(), // premier ajout seulement
  ]);
  return true;
}

export interface VisitInput {
  cafeId: string;
  visitedOn: string; // AAAA-MM-JJ, jour civil de la ville du café
  notePrivate?: string | null;
  photoR2Key?: string | null;
  position?: Position | null;
}

/**
 * Consigne une visite. `position` sert uniquement au calcul de `confirmation`, puis est jetée.
 * Une position ne vaut que pour aujourd'hui : c'est à l'appelant de ne pas la joindre à une autre date (POST /api/visits).
 * Une seule visite par café et par jour : un doublon est fusionné (confirmation conservée, note/photo complétées).
 * `replacedPhoto` : clé R2 de la photo que celle-ci remplace, à effacer.
 * `back` : ce geste est un retour (« Rebonjour ! »), lui-même confirmé sur place au moins 2 h après le premier tampon confirmé du même jour.
 * Le premier tampon garde son heure : un essai trop tôt ne décale jamais le départ.
 */
export async function addVisit(db: Db, userId: string, input: VisitInput, now = new Date()): Promise<Visit & { woffees: number; replacedPhoto: string | null; cafeStatus: string; back: boolean }> {
  const cafe = await visibleCafe(db, input.cafeId);
  const confirmation = cafe.status === 'closed' ? 'declared' : confirmationFor(cafe, input.position);
  const note = input.notePrivate?.trim().slice(0, NOTE_MAX) || null;
  const sameDay = () => db.select().from(visits)
    .where(and(eq(visits.userId, userId), eq(visits.cafeId, input.cafeId), eq(visits.visitedOn, input.visitedOn))).get();

  let v: Visit;
  let same = await sameDay();
  if (!same) {
    // L'index unique (user, café, jour) départage deux requêtes simultanées : la perdante fusionne.
    [v] = await db.insert(visits).values({
      id: ulid(), userId, cafeId: input.cafeId, visitedOn: input.visitedOn, confirmation,
      notePrivate: note, photoR2Key: input.photoR2Key ?? null, createdAt: now,
      confirmedAt: confirmation === 'confirmed' ? now : null,
    }).onConflictDoNothing().returning();
    if (!v) same = await sameDay();
  }
  if (same) {
    [v] = await db.update(visits).set({
      confirmation: same.confirmation === 'confirmed' ? 'confirmed' : confirmation,
      confirmedAt: same.confirmedAt ?? (confirmation === 'confirmed' ? now : null),
      retro: null, // une vraie visite du même jour remplace le souvenir
      notePrivate: note ?? same.notePrivate,
      photoR2Key: input.photoR2Key ?? same.photoR2Key,
    }).where(eq(visits.id, same.id)).returning();
  }
  const replacedPhoto = input.photoR2Key && same?.photoR2Key ? same.photoR2Key : null;
  const back = confirmation === 'confirmed' && same?.confirmation === 'confirmed' && !!same.confirmedAt && +now - +same.confirmedAt >= REBONJOUR_GAP_MS;
  return { ...v!, woffees: await awardVisit(db, userId, v!), replacedPhoto, cafeStatus: cafe.status, back };
}

/** Supprime une visite du membre et annule ses woffees (écriture inverse). Renvoie la clé R2 de la photo à effacer. */
export async function deleteVisit(db: Db, userId: string, visitId: string): Promise<{ photoR2Key: string | null }> {
  const v = await db.select().from(visits).where(and(eq(visits.id, visitId), eq(visits.userId, userId))).get();
  if (!v) throw new NotFoundError('visite introuvable');
  const reversal = await reversalFor(db, userId, visitId);
  // Le bonus souvenir (+5, ref retro:<cafeId>) part avec le dernier souvenir du café (ou la visite qui l'a absorbé).
  const otherRetro = await db.select({ id: visits.id }).from(visits)
    .where(and(eq(visits.userId, userId), eq(visits.cafeId, v.cafeId), isNotNull(visits.retro), ne(visits.id, visitId))).get();
  const retroReversal = otherRetro ? null : await reversalFor(db, userId, `retro:${v.cafeId}`);
  await db.batch([
    db.delete(visits).where(eq(visits.id, visitId)),
    ...[reversal, retroReversal].filter((r) => r !== null).map((r) => db.insert(woffeeLedger).values(r)),
  ]);
  return { photoR2Key: v.photoR2Key };
}

/**
 * Complète un passage du membre après coup (ticket de tampon) : une note non vide remplace la précédente, une photo aussi.
 * Rien d'autre ne bouge : ni date, ni confirmation, ni woffees. `replacedPhoto` : clé R2 de la photo remplacée, à effacer.
 */
export async function completeVisit(db: Db, userId: string, visitId: string, input: { notePrivate?: string | null; photoR2Key?: string | null }): Promise<{ replacedPhoto: string | null }> {
  const mine = and(eq(visits.id, visitId), eq(visits.userId, userId));
  const v = await db.select({ photo: visits.photoR2Key }).from(visits).where(mine).get();
  if (!v) throw new NotFoundError('visite introuvable');
  const note = input.notePrivate?.trim().slice(0, NOTE_MAX) || null;
  if (note || input.photoR2Key) await db.update(visits).set({ ...(note && { notePrivate: note }), ...(input.photoR2Key && { photoR2Key: input.photoR2Key }) }).where(mine);
  return { replacedPhoto: input.photoR2Key && v.photo ? v.photo : null };
}

/** Note ce que le membre a bu lors d'une de ses visites, ou l'efface (null). Aucun woffee : on ne paie pas une déclaration invérifiable. */
export async function setVisitDrink(db: Db, userId: string, visitId: string, drink: Drink | null): Promise<void> {
  const [v] = await db.update(visits).set({ drink }).where(and(eq(visits.id, visitId), eq(visits.userId, userId))).returning({ id: visits.id });
  if (!v) throw new NotFoundError('visite introuvable');
}

/**
 * Corrige le jour d'un passage noté ou d'un souvenir (AAAA-MM-JJ, jamais dans le futur). Un souvenir au mois ou sans date devient daté au jour.
 * Un passage confirmé garde sa date : c'est le serveur qui l'a constatée sur place. Les woffees suivent l'id du passage, ils ne bougent pas.
 */
export async function setVisitDate(db: Db, userId: string, visitId: string, day: string, now = new Date()): Promise<void> {
  const v = await db.select().from(visits).where(and(eq(visits.id, visitId), eq(visits.userId, userId))).get();
  if (!v) throw new NotFoundError('visite introuvable');
  if (v.confirmation === 'confirmed') throw new InvalidVisitError('passage confirmé sur place');
  if (!PAST_DAY.test(day)) throw new InvalidVisitError(`date invalide : ${day}`);
  const { visitedOn } = pastVisitDate(day, await jourDuCafe(db, v.cafeId, now));
  const twin = await db.select({ id: visits.id }).from(visits)
    .where(and(eq(visits.userId, userId), eq(visits.cafeId, v.cafeId), eq(visits.visitedOn, visitedOn), ne(visits.id, visitId))).get();
  if (twin) throw new InvalidVisitError('déjà un passage ce jour-là dans ce café');
  await db.update(visits).set({ visitedOn, retro: v.retro && 'day' }).where(eq(visits.id, visitId));
}

// ── Visites passées (« souvenirs ») ─────────────────────────────────────────

export const PAST_VISITS_MAX = 60;
const PAST_DAY = /^\d{4}-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])$/;
const PAST_MONTH = /^\d{4}-(0[1-9]|1[0-2])$/;
export interface PastVisitInput { cafeId: string; visitedOn?: string | null } // 'AAAA-MM-JJ', 'AAAA-MM' ou rien (date inconnue)
export interface PastVisitsResult { added: Visit[]; woffees: number; newBadges: string[]; completedCities: string[] }

async function keyedVisitId(userId: string, key: string, cafeId: string): Promise<string> {
  const h = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(JSON.stringify([userId, key, cafeId])));
  return [...new Uint8Array(h, 0, 16)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

/** Date stockée et précision d'un souvenir. Jamais après `today`, le jour qu'il est dans la ville du café, ni avant 2000. */
export function pastVisitDate(raw: string | null | undefined, today = local(new Date()).day): { visitedOn: string; retro: NonNullable<Visit['retro']> } {
  if (!raw) return { visitedOn: today, retro: 'unknown' };
  if (PAST_MONTH.test(raw) && raw >= '2000-01' && raw <= today.slice(0, 7)) return { visitedOn: `${raw}-01`, retro: 'month' };
  if (PAST_DAY.test(raw) && raw >= '2000-01-01' && raw <= today && new Date(`${raw}T00:00:00Z`).toISOString().startsWith(raw)) return { visitedOn: raw, retro: 'day' };
  throw new InvalidVisitError(`date invalide : ${raw}`);
}

/**
 * Remplit le passeport avec des visites passées : toujours `declared`, marquées `retro`.
 * Elles comptent pour les timbres (cafés distincts), jamais pour Local Legend, le classement ni la Couronne (visites confirmées).
 * +5 woffees une seule fois par café (ref retro:<cafeId>), et rien si une autre visite de ce café a déjà rapporté.
 * Un jour déjà consigné pour ce café est conservé tel quel (index unique, la visite existante l'emporte).
 * Tout ou rien : une date invalide ou un café invisible rejette l'appel avant toute écriture.
 * `key` : clé d'envoi tirée par l'app. L'id du passage en découle, la clé primaire écarte donc le renvoi, même un autre jour ou après une correction de date.
 * shortcut: un souvenir supprimé puis renvoyé avec la même clé revient, garder les clés dans une table si cela arrive.
 */
export async function addPastVisits(db: Db, userId: string, items: PastVisitInput[], now = new Date(), key?: string): Promise<PastVisitsResult> {
  if (items.length > PAST_VISITS_MAX) throw new InvalidVisitError(`${PAST_VISITS_MAX} cafés au plus par envoi`);
  const unique = [...new Map(items.map((i) => [i.cafeId, i])).values()];
  const ids = unique.map((i) => i.cafeId);
  if (!ids.length) return { added: [], woffees: 0, newBadges: [], completedCities: [] };
  const found = await db.select({ id: cafes.id, cityId: cafes.cityId, citySlug: cities.slug, timezone: cities.timezone }).from(cafes)
    .innerJoin(cities, eq(cities.id, cafes.cityId))
    .where(and(inArray(cafes.id, ids), inArray(cafes.status, [...VISIBLE_CAFE_STATUS])));
  if (found.length !== ids.length) throw new NotFoundError('café introuvable');
  const dated = unique.map((i) => ({ cafeId: i.cafeId, ...pastVisitDate(i.visitedOn, local(now, found.find((f) => f.id === i.cafeId)!.timezone).day) }));

  const before = new Set((await db.selectDistinct({ cafeId: visits.cafeId }).from(visits).where(eq(visits.userId, userId))).map((r) => r.cafeId));
  // Une requête par ligne, en un seul batch : D1 limite à 100 paramètres liés par requête.
  const visitIds = await Promise.all(ids.map((cafeId) => (key ? keyedVisitId(userId, key, cafeId) : ulid())));
  const [first, ...rest] = dated.map((d, i) => db.insert(visits).values({
    id: visitIds[i], userId, cafeId: d.cafeId, visitedOn: d.visitedOn, retro: d.retro, confirmation: 'declared', createdAt: now,
  }).onConflictDoNothing().returning());
  const added = (await db.batch([first, ...rest])).flat();

  let woffees = 0;
  for (const cafeId of new Set(added.map((v) => v.cafeId))) {
    woffees += await creditDeclared(db, userId, cafeId, 'retro', `retro:${cafeId}`);
  }
  const badges = await evaluateBadges(db, userId, now);

  // Visa complété par cet envoi : tous les cafés de la sélection de la ville sont désormais au passeport.
  const after = new Set([...before, ...added.map((v) => v.cafeId)]);
  const completedCities: string[] = [];
  for (const [cityId, citySlug] of new Map(found.map((f) => [f.cityId, f.citySlug]))) {
    const ref = await cityReferenceCafeIds(db, cityId);
    if (ref.length && ref.some((id) => !before.has(id)) && ref.every((id) => after.has(id))) completedCities.push(citySlug);
  }
  return { added, woffees: woffees + badges.woffees, newBadges: badges.newly, completedCities };
}

const placeCols = {
  cafeId: cafes.id, cafeName: cafes.name, cafeSlug: cafes.slug, cafeAddress: cafes.address, cafeStatus: cafes.status,
  citySlug: cities.slug, cityName: cities.nameFr, countrySlug: countries.slug, countryName: countries.nameFr, timezone: cities.timezone,
};

/** Historique complet de l'utilisateur (le sien uniquement : contient ses notes privées). */
export function listVisits(db: Db, userId: string) {
  return db.select({
    id: visits.id, visitedOn: visits.visitedOn, confirmation: visits.confirmation, retro: visits.retro,
    notePrivate: visits.notePrivate, photoR2Key: visits.photoR2Key, drink: visits.drink, confirmedAt: visits.confirmedAt, createdAt: visits.createdAt, ...placeCols,
  }).from(visits)
    .innerJoin(cafes, eq(cafes.id, visits.cafeId))
    .innerJoin(cities, eq(cities.id, cafes.cityId))
    .innerJoin(countries, eq(countries.id, cities.countryId))
    .where(eq(visits.userId, userId))
    .orderBy(desc(visits.visitedOn), desc(visits.createdAt));
}

/** Filtres du journal, tels qu'ils sont dans l'URL (vide = tous). */
export interface JournalFilters { ville: string; statut: string; annee: string; cafe: string }
export const JOURNAL_PAGE = 30;
const undated = sql<number>`(${visits.retro} IS 'unknown')`;
const createdMs = sql<number>`${visits.createdAt}`;
/** Ville : l'identifiant, ou le slug des anciens liens. */
const journalWhere = (userId: string, f: JournalFilters) => and(eq(visits.userId, userId),
  f.statut === 'souvenir' ? isNotNull(visits.retro) : f.statut ? and(isNull(visits.retro), eq(visits.confirmation, f.statut as Visit['confirmation'])) : undefined,
  f.ville ? or(eq(cities.id, f.ville), eq(cities.slug, f.ville)) : undefined,
  f.cafe ? eq(visits.cafeId, f.cafe) : undefined,
  f.annee ? and(sql`NOT ${undated}`, sql`substr(${visits.visitedOn}, 1, 4) = ${f.annee}`) : undefined);

/** Curseur d'une tranche du journal, tel que `journalPage` le rend. */
export const JOURNAL_CURSOR = /^([01])\.(\d{4}-\d{2}-\d{2})\.(\d+)\.([\w-]+)$/;

/**
 * Une tranche du journal, du plus récent au plus ancien, souvenirs sans date en dernier. `after` : curseur rendu par la tranche précédente
 * (clé de tri complète, donc stable même si un passage est ajouté ou supprimé entre-temps). `next` : null à la fin.
 */
export async function journalPage(db: Db, userId: string, f: JournalFilters, { limit = JOURNAL_PAGE, after = '' } = {}) {
  const c = JOURNAL_CURSOR.exec(after);
  const rows = await db.select({
    id: visits.id, visitedOn: visits.visitedOn, confirmation: visits.confirmation, retro: visits.retro,
    notePrivate: visits.notePrivate, photoR2Key: visits.photoR2Key, drink: visits.drink, undated, createdMs, ...placeCols,
  }).from(visits)
    .innerJoin(cafes, eq(cafes.id, visits.cafeId))
    .innerJoin(cities, eq(cities.id, cafes.cityId))
    .innerJoin(countries, eq(countries.id, cities.countryId))
    .where(and(journalWhere(userId, f),
      c ? sql`(-${undated}, ${visits.visitedOn}, ${visits.createdAt}, ${visits.id}) < (${-Number(c[1])}, ${c[2]}, ${Number(c[3])}, ${c[4]})` : undefined))
    .orderBy(undated, desc(visits.visitedOn), desc(visits.createdAt), desc(visits.id)).limit(limit + 1);
  const last = rows.length > limit ? rows[limit - 1] : null;
  return { visits: rows.slice(0, limit), next: last && [last.undated, last.visitedOn, last.createdMs, last.id].join('.') };
}

/** Cafés du passeport avec leur nombre de passages et la dernière date connue (`last` : AAAA-MM pour un souvenir daté au mois, qui se range après les jours de ce mois) : filtres et totaux du journal, « Mes cafés ». */
export function journalCafes(db: Db, userId: string) {
  return db.select({
    ...placeCols, cityId: cities.id, quartier: cafes.quartier, n: count(),
    onSite: sql<number>`MAX(${visits.confirmation} = 'confirmed')`, noted: sql<number>`MAX(${visits.retro} IS NULL)`,
    last: sql<string | null>`MAX(CASE WHEN ${undated} THEN NULL WHEN ${visits.retro} IS 'month' THEN substr(${visits.visitedOn}, 1, 7) ELSE ${visits.visitedOn} END)`,
    years: sql<string | null>`GROUP_CONCAT(DISTINCT CASE WHEN ${undated} THEN NULL ELSE substr(${visits.visitedOn}, 1, 4) END)`,
  }).from(visits)
    .innerJoin(cafes, eq(cafes.id, visits.cafeId))
    .innerJoin(cities, eq(cities.id, cafes.cityId))
    .innerJoin(countries, eq(countries.id, cities.countryId))
    .where(eq(visits.userId, userId)).groupBy(cafes.id);
}

/** Statut d'un café de « Mes cafés » : le meilleur de ses passages. */
export const albumStatus = (c: { onSite: number; noted: number }) => (c.onSite ? 'confirmed' : c.noted ? 'declared' : 'souvenir');
/** Villes et années que les filtres du journal proposent. */
export const journalChoices = (mine: Awaited<ReturnType<typeof journalCafes>>) => ({
  villes: [...new Map(mine.map((c) => [c.cityId, c.cityName])).entries()].sort((a, b) => a[1].localeCompare(b[1], 'fr')),
  annees: [...new Set(mine.flatMap((c) => c.years?.split(',') ?? []))].sort().reverse(),
});

/** Nombre de passages pour ces filtres. */
export async function journalCount(db: Db, userId: string, f: JournalFilters) {
  const r = await db.select({ n: count() }).from(visits).innerJoin(cafes, eq(cafes.id, visits.cafeId)).innerJoin(cities, eq(cities.id, cafes.cityId))
    .where(journalWhere(userId, f)).get();
  return r?.n ?? 0;
}

export function listFavorites(db: Db, userId: string) {
  return db.select({ createdAt: favorites.createdAt, ...placeCols }).from(favorites)
    .innerJoin(cafes, eq(cafes.id, favorites.cafeId))
    .innerJoin(cities, eq(cities.id, cafes.cityId))
    .innerJoin(countries, eq(countries.id, cities.countryId))
    .where(and(eq(favorites.userId, userId), inArray(cafes.status, [...VISIBLE_CAFE_STATUS])))
    .orderBy(desc(favorites.createdAt));
}

/** « À visiter » rangé : ce qui reste à visiter, puis ce qui l'est déjà. `statuses` : le statut de chaque café pour ce membre. */
export async function loadToVisit(db: Db, userId: string) {
  const [favs, visits] = await Promise.all([listFavorites(db, userId), listVisits(db, userId)]);
  const statuses = cafeStatuses(visits, favs.map((f) => f.cafeId)), [done, todo] = [true, false].map((v) => favs.filter((f) => isVisited(statuses.get(f.cafeId)) === v));
  return { todo, done, statuses };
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
  const rows = await db.select({ cafeId: collectionItems.cafeId }).from(collections)
    .innerJoin(collectionItems, and(eq(collectionItems.collectionId, collections.id), eq(collectionItems.version, collections.version)))
    .where(and(eq(collections.kind, 'city_reference'), eq(collections.cityId, cityId)));
  return rows.map((r) => r.cafeId);
}

/**
 * Progression « Liège 7/12 » : cafés distincts visités parmi la liste de référence courante de la ville.
 * null si la ville n'existe pas ou n'a pas de liste de référence.
 */
export async function cityProgress(db: Db, userId: string, citySlug: string): Promise<{ visited: number; total: number } | null> {
  const r = await db.select({ total: countDistinct(collectionItems.cafeId), visited: countDistinct(visits.cafeId) }).from(cities)
    .innerJoin(collections, and(eq(collections.cityId, cities.id), eq(collections.kind, 'city_reference')))
    .innerJoin(collectionItems, and(eq(collectionItems.collectionId, collections.id), eq(collectionItems.version, collections.version)))
    .leftJoin(visits, and(eq(visits.cafeId, collectionItems.cafeId), eq(visits.userId, userId)))
    .where(eq(cities.slug, citySlug)).get();
  return r?.total ? r : null;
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

/** Stocke la photo (privée) sous visits/{userId}/{ulid}, sans la position qu'elle porterait. */
export async function storeVisitPhoto(bucket: R2Bucket, userId: string, file: File, contentType: string): Promise<string> {
  const key = `visits/${userId}/${ulid()}`;
  await bucket.put(key, stripGps(await file.arrayBuffer()), { httpMetadata: { contentType } });
  return key;
}
