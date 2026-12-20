// Moteur de progression du passeport. Règles versionnées ; un badge acquis n'est jamais retiré.
import { and, eq, type SQL } from 'drizzle-orm';
import type { Db } from '../db/client';
import { cafes, cities, collectionItems, collections, userBadges, visits } from '../db/schema';

/**
 * Règles v1. Invariant (anti-répétition) : tout compteur porte sur des cafés ou des villes DISTINCTS.
 * Ni le nombre de visites d'un même café, ni une note, ni une photo, ni le statut confirmé/déclaré
 * ne fait progresser un badge.
 */
export const BADGE_RULES = {
  version: 1,
  badges: {
    'first-sip': { name: 'First Sip', description: 'Un premier café consigné.', target: 1 },
    'local-legend': { name: 'Local Legend', description: 'Tous les cafés de la sélection d’une ville.', target: null },
    'coffee-traveller': { name: 'Coffee Traveller', description: 'Des cafés visités dans 5 villes.', target: 5 },
    'hidden-gems': { name: 'Hidden Gems', description: '5 adresses de la collection « Pépites ».', target: 5 },
    'espresso-explorer': { name: 'Espresso Explorer', description: '50 cafés différents.', target: 50 },
  },
} as const;

export type BadgeKind = keyof typeof BADGE_RULES.badges;
export const HIDDEN_GEMS_SLUG = 'hidden-gems';

/** `local-legend:liege` → `local-legend`. */
export const badgeKind = (badgeId: string) => badgeId.split(':')[0] as BadgeKind;

export interface Progress { current: number; target: number }
export interface BadgeEvaluation { awarded: string[]; newly: string[]; progress: Record<string, Progress> }

async function currentItems(db: Db, where: SQL | undefined) {
  const cols = await db.select({ id: collections.id, version: collections.version, citySlug: cities.slug })
    .from(collections).leftJoin(cities, eq(cities.id, collections.cityId)).where(where);
  return Promise.all(cols.map(async (c) => ({
    citySlug: c.citySlug,
    cafeIds: (await db.select({ cafeId: collectionItems.cafeId }).from(collectionItems)
      .where(and(eq(collectionItems.collectionId, c.id), eq(collectionItems.version, c.version)))).map((r) => r.cafeId),
  })));
}

/** Calcule la progression et attribue (sans jamais retirer) les badges éligibles. */
export async function evaluateBadges(db: Db, userId: string, now = new Date()): Promise<BadgeEvaluation> {
  const visited = await db.selectDistinct({ cafeId: visits.cafeId, cityId: cafes.cityId })
    .from(visits).innerJoin(cafes, eq(cafes.id, visits.cafeId)).where(eq(visits.userId, userId));
  const cafeSet = new Set(visited.map((v) => v.cafeId));
  const cityCount = new Set(visited.map((v) => v.cityId)).size;
  const inSet = (ids: string[]) => ids.filter((id) => cafeSet.has(id)).length;

  const { badges: B } = BADGE_RULES;
  const progress: Record<string, Progress> = {
    'first-sip': { current: Math.min(cafeSet.size, B['first-sip'].target), target: B['first-sip'].target },
    'coffee-traveller': { current: cityCount, target: B['coffee-traveller'].target },
    'espresso-explorer': { current: cafeSet.size, target: B['espresso-explorer'].target },
  };
  for (const ref of await currentItems(db, eq(collections.kind, 'city_reference'))) {
    if (ref.citySlug && ref.cafeIds.length) progress[`local-legend:${ref.citySlug}`] = { current: inSet(ref.cafeIds), target: ref.cafeIds.length };
  }
  const [gems] = await currentItems(db, and(eq(collections.kind, 'editorial'), eq(collections.slug, HIDDEN_GEMS_SLUG)));
  progress['hidden-gems'] = { current: gems ? inSet(gems.cafeIds) : 0, target: B['hidden-gems'].target };

  const before = new Set((await db.select({ id: userBadges.badgeId }).from(userBadges).where(eq(userBadges.userId, userId))).map((r) => r.id));
  const eligible = Object.entries(progress).filter(([, p]) => p.target > 0 && p.current >= p.target).map(([id]) => id);
  const newly = eligible.filter((id) => !before.has(id));
  if (newly.length) {
    await db.insert(userBadges)
      .values(newly.map((badgeId) => ({ userId, badgeId, ruleVersion: BADGE_RULES.version, awardedAt: now })))
      .onConflictDoNothing();
  }
  return { awarded: [...before, ...newly], newly, progress };
}

/** Badges détenus avec leur date (affichage). */
export function listUserBadges(db: Db, userId: string) {
  return db.select().from(userBadges).where(eq(userBadges.userId, userId));
}

