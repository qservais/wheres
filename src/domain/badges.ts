// Moteur de progression du passeport. Règles versionnées ; un badge acquis n'est jamais retiré.
import { and, eq, inArray, type SQL } from 'drizzle-orm';
import type { Db } from '../db/client';
import { cafes, cities, collectionItems, collections, userBadges, visits } from '../db/schema';
import { fold } from './cafes';
import { credit, WOFFEE_RULES } from './woffees';

/**
 * Règles v2 (v1 : transversaux + Local Legend sur toutes visites). Invariant (anti-répétition) : tout compteur porte
 * sur des cafés ou des villes DISTINCTS ; ni le nombre de visites d'un café, ni une note, ni une photo ne font progresser.
 * Seul le palier final « Local Legend » exige des visites confirmées sur place (un Local Legend v1 reste acquis).
 *
 * Identifiants : `first-sip`, `bronze:liege`, `local-legend:liege`, `quartier:liege:outremeuse`, `theme:liege:brunch`.
 */
export const BADGE_RULES = {
  version: 2,
  badges: {
    'first-sip': { name: 'First Sip', description: 'Un premier café consigné.', target: 1 },
    'coffee-traveller': { name: 'Coffee Traveller', description: 'Des cafés visités dans 5 villes.', target: 5 },
    'hidden-gems': { name: 'Hidden Gems', description: '5 adresses de la collection « Pépites ».', target: 5 },
    'espresso-explorer': { name: 'Espresso Explorer', description: '50 cafés différents.', target: 50 },
    // Paliers de ville, sur la sélection de référence : 5, 10, la moitié, toute la sélection (confirmée).
    bronze: { name: 'Bronze', description: '5 cafés de la sélection.', target: 5 },
    argent: { name: 'Argent', description: '10 cafés de la sélection.', target: 10 },
    or: { name: 'Or', description: 'La moitié de la sélection.', target: null },
    'local-legend': { name: 'Local Legend', description: 'Toute la sélection, visites confirmées sur place.', target: null },
    quartier: { name: 'Quartier', description: 'Tous les cafés d’un quartier.', target: null },
    theme: { name: 'Thème', description: 'Tous les cafés d’un thème.', target: null },
  },
  /** Timbres thématiques : tag des cafés → nom du timbre. */
  themes: { torrefaction: 'Torréfacteurs', brunch: 'Brunch', matcha: 'Matcha' } as Record<string, string>,
  /** Un quartier ou un thème ne fait un timbre qu'à partir de 2 cafés. */
  minGroup: 2,
} as const;

export type BadgeKind = keyof typeof BADGE_RULES.badges;
export type BadgeFamily = 'ville' | 'quartier' | 'theme' | 'voyage';
export const HIDDEN_GEMS_SLUG = 'hidden-gems';

/** `local-legend:liege` → `local-legend`. */
export const badgeKind = (badgeId: string) => badgeId.split(':')[0] as BadgeKind;
export const badgeCity = (badgeId: string): string | undefined => badgeId.split(':')[1];
export const badgeFamily = (badgeId: string): BadgeFamily => {
  const k = badgeKind(badgeId);
  return k === 'quartier' ? 'quartier' : k === 'theme' ? 'theme' : badgeId.includes(':') ? 'ville' : 'voyage';
};
export const CITY_TIERS = ['bronze', 'argent', 'or', 'local-legend'] as const;

export interface Progress { current: number; target: number }
/** Libellé d'un timbre : `name` (« Outremeuse », « Bronze »…), ville éventuelle. */
export interface BadgeInfo { name: string; description: string; family: BadgeFamily; city?: string; citySlug?: string }
export interface BadgeEvaluation { awarded: string[]; newly: string[]; progress: Record<string, Progress>; info: Record<string, BadgeInfo>; woffees: number }

/** Paliers d'une ville de `n` cafés : cibles strictement croissantes et inférieures à n (Local Legend = n). */
export function cityTiers(n: number): { kind: (typeof CITY_TIERS)[number]; target: number }[] {
  const out: { kind: (typeof CITY_TIERS)[number]; target: number }[] = [];
  for (const [kind, target] of [['bronze', 5], ['argent', 10], ['or', Math.ceil(n / 2)]] as const) {
    if (target < n && target > (out.at(-1)?.target ?? 0)) out.push({ kind, target });
  }
  if (n > 0) out.push({ kind: 'local-legend', target: n });
  return out;
}

async function currentItems(db: Db, where: SQL | undefined) {
  const cols = await db.select({ id: collections.id, version: collections.version, citySlug: cities.slug, cityName: cities.nameFr })
    .from(collections).leftJoin(cities, eq(cities.id, collections.cityId)).where(where);
  return Promise.all(cols.map(async (c) => ({
    citySlug: c.citySlug,
    cityName: c.cityName,
    cafeIds: (await db.select({ cafeId: collectionItems.cafeId }).from(collectionItems)
      .where(and(eq(collectionItems.collectionId, c.id), eq(collectionItems.version, c.version)))).map((r) => r.cafeId),
  })));
}

/** Calcule la progression et attribue (sans jamais retirer) les badges éligibles. */
export async function evaluateBadges(db: Db, userId: string, now = new Date()): Promise<BadgeEvaluation> {
  const visited = await db.selectDistinct({ cafeId: visits.cafeId, cityId: cafes.cityId, confirmation: visits.confirmation })
    .from(visits).innerJoin(cafes, eq(cafes.id, visits.cafeId)).where(eq(visits.userId, userId));
  const cafeSet = new Set(visited.map((v) => v.cafeId));
  const confirmedSet = new Set(visited.filter((v) => v.confirmation === 'confirmed').map((v) => v.cafeId));
  const cityCount = new Set(visited.map((v) => v.cityId)).size;
  const inSet = (ids: string[], set = cafeSet) => ids.filter((id) => set.has(id)).length;

  const { badges: B } = BADGE_RULES;
  const progress: Record<string, Progress> = {};
  const info: Record<string, BadgeInfo> = {};
  const add = (id: string, p: Progress, i: Omit<BadgeInfo, 'family'>) => { progress[id] = p; info[id] = { ...i, family: badgeFamily(id) }; };
  for (const k of ['first-sip', 'coffee-traveller', 'espresso-explorer'] as const) {
    add(k, { current: Math.min(k === 'coffee-traveller' ? cityCount : cafeSet.size, k === 'first-sip' ? 1 : Infinity), target: B[k].target }, B[k]);
  }

  for (const ref of await currentItems(db, eq(collections.kind, 'city_reference'))) {
    if (!ref.citySlug || !ref.cafeIds.length) continue;
    const city = { city: ref.cityName ?? ref.citySlug, citySlug: ref.citySlug };
    for (const t of cityTiers(ref.cafeIds.length)) {
      const legend = t.kind === 'local-legend';
      add(`${t.kind}:${ref.citySlug}`, { current: Math.min(inSet(ref.cafeIds, legend ? confirmedSet : cafeSet), t.target), target: t.target }, {
        name: B[t.kind].name, ...city,
        description: legend ? `Les ${t.target} cafés de ${city.city}, visites confirmées sur place.` : `${t.target} cafés de ${city.city}.`,
      });
    }
    const rows = await db.select({ id: cafes.id, quartier: cafes.quartier, tags: cafes.tags }).from(cafes).where(inArray(cafes.id, ref.cafeIds));
    const groups = new Map<string, { name: string; description: string; ids: string[] }>();
    const push = (id: string, name: string, description: string, cafeId: string) => {
      const g = groups.get(id) ?? { name, description, ids: [] };
      g.ids.push(cafeId);
      groups.set(id, g);
    };
    for (const r of rows) {
      if (r.quartier) push(`quartier:${ref.citySlug}:${fold(r.quartier).replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '')}`, r.quartier, `Tous les cafés du quartier ${r.quartier}.`, r.id);
      for (const tag of r.tags) {
        const name = BADGE_RULES.themes[tag];
        if (name) push(`theme:${ref.citySlug}:${tag}`, name, `Toutes les adresses « ${name} » de ${city.city}.`, r.id);
      }
    }
    for (const [id, g] of groups) {
      if (g.ids.length >= BADGE_RULES.minGroup) add(id, { current: inSet(g.ids), target: g.ids.length }, { name: g.name, description: g.description, ...city });
    }
  }
  const [gems] = await currentItems(db, and(eq(collections.kind, 'editorial'), eq(collections.slug, HIDDEN_GEMS_SLUG)));
  add('hidden-gems', { current: gems ? inSet(gems.cafeIds) : 0, target: B['hidden-gems'].target }, B['hidden-gems']);

  const before = new Set((await db.select({ id: userBadges.badgeId }).from(userBadges).where(eq(userBadges.userId, userId))).map((r) => r.id));
  const eligible = Object.entries(progress).filter(([, p]) => p.target > 0 && p.current >= p.target).map(([id]) => id);
  const newly = eligible.filter((id) => !before.has(id));
  let woffees = 0;
  if (newly.length) {
    await db.insert(userBadges)
      .values(newly.map((badgeId) => ({ userId, badgeId, ruleVersion: BADGE_RULES.version, awardedAt: now })))
      .onConflictDoNothing();
    for (const id of newly) woffees += await credit(db, userId, WOFFEE_RULES.badge, 'badge', id);
  }
  return { awarded: [...before, ...newly], newly, progress, info, woffees };
}

/** Badges détenus avec leur date (affichage). */
export function listUserBadges(db: Db, userId: string) {
  return db.select().from(userBadges).where(eq(userBadges.userId, userId));
}

