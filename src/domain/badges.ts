// Moteur de progression du passeport. Règles versionnées ; un badge acquis n'est jamais retiré.
import { and, count, countDistinct, eq, inArray, type SQL } from 'drizzle-orm';
import { chunks, type Db } from '../db/client';
import { cafes, cities, collectionItems, collections, reviews, userBadges, visits } from '../db/schema';
import { quartierSlug } from './cafes';
import { creditMany, WOFFEE_RULES } from './woffees';
import { contributionMetrics, ECLAIREUR_STICKERS } from './contributions';
import { ECLAIREURS } from '../lib/features';
import { evaluateSecrets } from './secret-stickers';
import { REBONJOUR } from '../lib/rebonjour';

/**
 * Règles v3 (v1 : transversaux + Local Legend sur toutes visites ; v2 : paliers, quartiers, thèmes ; v3 : bienvenue,
 * habitudes, voyage, avis, carnet complet, thème Filtre). Un badge acquis n'est jamais retiré, quelle que soit sa version.
 * Invariant (anti-répétition) : tout compteur porte sur des cafés, des villes, des quartiers ou des avis DISTINCTS ;
 * ni une note ni une photo ne font progresser. Les visites confirmées sur place sont exigées par Local Legend,
 * Premier tampon, J'y retourne, Weekend café et Mon café préféré.
 * `rebonjour` (confirmé lui aussi) ne se déduit pas des visites, une seule par café et par jour : il s'obtient au moment du second
 * tampon confirmé du jour (`back`, calculé par addVisit), puis reste acquis.
 * Dérogation assumée : `cafe-prefere` compte les visites confirmées d'un même café. Elle reste bornée par l'index unique
 * (membre, café, jour) : au plus une visite par café et par jour, donc 5 visites = 5 jours différents.
 *
 * Identifiants : `first-sip`, `bronze:liege`, `local-legend:liege`, `quartier:liege:outremeuse`, `theme:liege:brunch`,
 * `carnet-complet:liege`, `bonjour-cafe`, `tour-liege`…
 */
export const BADGE_RULES = {
  version: 3,
  badges: {
    'first-sip': { name: 'First Sip', description: 'Ton premier café au passeport. Le début des ennuis.', target: 1 },
    'coffee-traveller': { name: 'Coffee Traveller', description: 'Des cafés visités dans 5 villes.', target: 5 },
    'hidden-gems': { name: 'Hidden Gems', description: '5 adresses de la collection « Pépites ».', target: 5 },
    'espresso-explorer': { name: 'Espresso Explorer', description: '50 cafés différents.', target: 50 },
    // v3
    'bonjour-cafe': { name: 'Bonjour café', description: 'Bienvenue dans Where’s Coffee.', target: 1 },
    'premier-tampon': { name: 'Premier tampon', description: 'Ta première visite confirmée sur place.', target: 1 },
    'jy-retourne': { name: 'J’y retourne !', description: '3 cafés où tu es revenu, visites confirmées à des jours différents.', target: 3 },
    'cafe-prefere': { name: 'Mon café préféré', description: '5 visites confirmées du même café, 5 jours différents.', target: 5 },
    rebonjour: { name: 'Rebonjour !', description: 'Tu repasses ? Deux tampons au même café le même jour, espacés d’au moins 2 h.', target: 1 },
    'new-city': { name: 'Nouvelle ville', description: 'Des cafés visités dans 2 villes.', target: 2 },
    'three-cities': { name: '3 villes', description: 'Des cafés visités dans 3 villes.', target: 3 },
    'explorer-100': { name: '100 cafés', description: '100 cafés différents.', target: 100 },
    'tour-liege': { name: 'Tour de Liège', description: 'Des cafés dans 5 quartiers de Liège.', target: 5 },
    'hors-sentiers': { name: 'Hors des sentiers', description: '5 cafés de Liège hors du Centre et du Carré.', target: 5 },
    'weekend-cafe': { name: 'Weekend café', description: '5 cafés confirmés sur place un samedi ou un dimanche.', target: 5 },
    specialite: { name: 'Café de spécialité', description: '10 cafés de spécialité différents.', target: 10 },
    'grand-bonheur': { name: 'Petit café grand bonheur', description: 'Ton premier avis publié.', target: 1 },
    'one-more': { name: 'One More Coffee?', description: '10 avis publiés sur 10 cafés.', target: 10 },
    // Paliers de ville, sur la sélection de référence : 5, 10, la moitié, toute la sélection (confirmée).
    bronze: { name: 'Bronze', description: '5 cafés de la sélection.', target: 5 },
    argent: { name: 'Argent', description: '10 cafés de la sélection.', target: 10 },
    or: { name: 'Or', description: 'La moitié de la sélection.', target: null },
    'local-legend': { name: 'Local Legend', description: 'Toute la sélection, visites confirmées sur place. Les baristas te connaissent.', target: null },
    quartier: { name: 'Quartier', description: 'Tous les cafés d’un quartier.', target: null },
    theme: { name: 'Thème', description: 'Tous les cafés d’un thème.', target: null },
    'carnet-complet': { name: 'Carnet complet', description: 'Tous les stickers de quartier d’une ville.', target: null },
    // Les Éclaireurs du café : propositions validées par la rédaction (cibles : ECLAIREUR_STICKERS). Sans woffees.
    'coup-de-pouce': { name: 'Coup de pouce', description: 'Ta première proposition validée.', target: 1 },
    'oeil-de-lynx': { name: 'Œil de lynx', description: '5 corrections publiées.', target: 5 },
    'a-la-bonne-heure': { name: 'À la bonne heure', description: '5 corrections d’horaires publiées.', target: 5 },
    'denicheur-de-pepites': { name: 'Dénicheur de pépites', description: 'Un café que tu as proposé rejoint le guide.', target: 1 },
    paparazzi: { name: 'Paparazzi', description: '5 photos publiées.', target: 5 },
    'guide-du-coin': { name: 'Guide du coin', description: '15 propositions validées.', target: 15 },
    eclaireur: { name: 'Éclaireur', description: '30 propositions validées.', target: 30 },
    'la-redaction': { name: 'La rédaction', description: '100 propositions validées. Un titre pour rire : il ne donne aucun droit.', target: 100 },
  },
  /** Timbres thématiques : tag des cafés → nom du timbre. */
  themes: { torrefaction: 'Torréfacteurs', brunch: 'Brunch', matcha: 'Matcha', filtre: 'Filtre' } as Record<string, string>,
  /** Un quartier ou un thème ne fait un timbre qu'à partir de 2 cafés. */
  minGroup: 2,
  /** Tag des cafés de spécialité (FILTER_TAGS). */
  specialtyTag: 'specialty',
  /** Tour de Liège et Hors des sentiers : ville et quartier central exclu. */
  liege: { slug: 'liege', centre: ['Centre', 'Le Carré', 'Centre / Carré'] as readonly string[] }, // le dernier : nom d'avant le 24/12/2026
  /** Badges acquis sans gain de woffees. */
  noWoffees: ['bonjour-cafe', 'coup-de-pouce', 'oeil-de-lynx', 'a-la-bonne-heure', 'denicheur-de-pepites', 'paparazzi', 'guide-du-coin', 'eclaireur', 'la-redaction'] as readonly string[],
} as const;

/** Ce que rapporte à coup sûr un tout premier tampon confirmé sur place : la visite, plus les stickers qu'elle débloque (cible 1). */
export const FIRST_STAMP_BADGES = ['first-sip', 'premier-tampon'] as const;
export const FIRST_STAMP_WOFFEES = WOFFEE_RULES.firstConfirmedVisit
  + FIRST_STAMP_BADGES.filter((id) => !BADGE_RULES.noWoffees.includes(id)).length * WOFFEE_RULES.badge;

export type BadgeKind = keyof typeof BADGE_RULES.badges;
/** `boutique` : stickers échangés contre des woffees (src/domain/shop.ts), jamais des badges. */
export type BadgeFamily = 'ville' | 'quartier' | 'theme' | 'voyage' | 'bienvenue' | 'habitudes' | 'avis' | 'boutique' | 'eclaireurs';
export const HIDDEN_GEMS_SLUG = 'hidden-gems';
const FAMILY: Record<string, BadgeFamily> = {
  quartier: 'quartier', theme: 'theme',
  'bonjour-cafe': 'bienvenue', 'premier-tampon': 'bienvenue',
  'jy-retourne': 'habitudes', 'cafe-prefere': 'habitudes', rebonjour: 'habitudes', 'weekend-cafe': 'habitudes', specialite: 'habitudes',
  'grand-bonheur': 'avis', 'one-more': 'avis',
  'coup-de-pouce': 'eclaireurs', 'oeil-de-lynx': 'eclaireurs', 'a-la-bonne-heure': 'eclaireurs', 'denicheur-de-pepites': 'eclaireurs',
  paparazzi: 'eclaireurs', 'guide-du-coin': 'eclaireurs', eclaireur: 'eclaireurs', 'la-redaction': 'eclaireurs',
};

/** `local-legend:liege` → `local-legend`. */
export const badgeKind = (badgeId: string) => badgeId.split(':')[0] as BadgeKind;
export const badgeCity = (badgeId: string): string | undefined => badgeId.split(':')[1];
export const badgeFamily = (badgeId: string): BadgeFamily => FAMILY[badgeKind(badgeId)] ?? (badgeId.includes(':') ? 'ville' : 'voyage');
export const CITY_TIERS = ['bronze', 'argent', 'or', 'local-legend'] as const;

export interface Progress { current: number; target: number }
/**
 * Libellé d'un timbre : `name` (« Outremeuse », « Bronze »…), ville éventuelle.
 * `out` : hors d'atteinte aujourd'hui (le guide publie moins de villes ou de cafés que la cible, ou la collection n'existe pas) ;
 * un tel objectif n'est plus proposé, un sticker déjà obtenu reste affiché.
 */
export interface BadgeInfo { name: string; description: string; family: BadgeFamily; city?: string; citySlug?: string; out?: true }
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

/** Cafés de la version courante des sélections demandées, regroupés par sélection : une seule lecture. */
async function currentItems(db: Db, where: SQL | undefined) {
  const rows = await db.select({ col: collections.id, citySlug: cities.slug, cityName: cities.nameFr, id: cafes.id, quartier: cafes.quartier, tags: cafes.tags })
    .from(collections)
    .innerJoin(collectionItems, and(eq(collectionItems.collectionId, collections.id), eq(collectionItems.version, collections.version)))
    .innerJoin(cafes, eq(cafes.id, collectionItems.cafeId))
    .leftJoin(cities, eq(cities.id, collections.cityId)).where(where);
  return Object.values(Object.groupBy(rows, (r) => r.col)).map((g) => ({ citySlug: g![0].citySlug, cityName: g![0].cityName, cafeIds: g!.map((r) => r.id), rows: g! }));
}

const isWeekend = (day: string) => [0, 6].includes(new Date(`${day}T12:00:00Z`).getUTCDay()); // visited_on : jour civil de la ville du café
const distinct = <T>(xs: T[]) => new Set(xs).size;

/** Lectures du guide communes à tous les membres : sélections de référence avec leurs cafés, pépites, compteurs. */
export const loadGuide = (db: Db) => Promise.all([
  currentItems(db, eq(collections.kind, 'city_reference')),
  currentItems(db, and(eq(collections.kind, 'editorial'), eq(collections.slug, HIDDEN_GEMS_SLUG))),
  db.select({ cities: countDistinct(cafes.cityId), cafes: count() }).from(cafes).innerJoin(cities, eq(cities.id, cafes.cityId))
    .where(and(inArray(cafes.status, ['published', 'temp_closed']), eq(cities.status, 'published'))).get(),
]);

/** Calcule la progression et attribue (sans jamais retirer) les badges éligibles. */
/** `award: false` = lecture seule (progression sans attribution ni woffees), pour l'affichage. `guide` : lectures déjà faites, pour un lot de membres. `back` : la visite qu'on vient d'enregistrer est un retour (addVisit). */
export async function evaluateBadges(db: Db, userId: string, now = new Date(), { award = true, guide: guideP = loadGuide(db), back = false } = {}): Promise<BadgeEvaluation> {
  const [visited, reviewed, beforeRows, validated, [refs, [gems], guide]] = await Promise.all([
    db.select({ cafeId: visits.cafeId, cityId: cafes.cityId, citySlug: cities.slug, confirmation: visits.confirmation, visitedOn: visits.visitedOn, quartier: cafes.quartier, tags: cafes.tags })
      .from(visits).innerJoin(cafes, eq(cafes.id, visits.cafeId)).innerJoin(cities, eq(cities.id, cafes.cityId)).where(eq(visits.userId, userId)),
    db.selectDistinct({ cafeId: reviews.cafeId }).from(reviews).where(and(eq(reviews.userId, userId), eq(reviews.status, 'published'))),
    db.select({ id: userBadges.badgeId }).from(userBadges).where(eq(userBadges.userId, userId)),
    contributionMetrics(db, userId),
    guideP,
  ]);
  const before = new Set(beforeRows.map((r) => r.id));
  const cafeSet = new Set(visited.map((v) => v.cafeId));
  const confirmed = visited.filter((v) => v.confirmation === 'confirmed');
  const confirmedSet = new Set(confirmed.map((v) => v.cafeId));
  const cityCount = distinct(visited.map((v) => v.cityId));
  const inSet = (ids: string[], set = cafeSet) => ids.filter((id) => set.has(id)).length;
  // Visites confirmées par café : une par jour au plus (index unique), donc autant de jours différents.
  const confirmedDays = new Map<string, number>();
  for (const v of confirmed) confirmedDays.set(v.cafeId, (confirmedDays.get(v.cafeId) ?? 0) + 1);
  const { slug: liegeSlug, centre } = BADGE_RULES.liege;
  const liege = visited.filter((v) => v.citySlug === liegeSlug && v.quartier);
  const liegeCity = { city: 'Liège', citySlug: liegeSlug };

  const { badges: B } = BADGE_RULES;
  const progress: Record<string, Progress> = {};
  const info: Record<string, BadgeInfo> = {};
  const add = (id: string, p: Progress, i: Omit<BadgeInfo, 'family'>) => { progress[id] = p; info[id] = { ...i, family: badgeFamily(id) }; };
  // Ce que le guide permet aujourd'hui : au-delà, l'objectif est marqué hors d'atteinte.
  const cap: Partial<Record<keyof typeof B, number>> = {
    'new-city': guide?.cities, 'three-cities': guide?.cities, 'coffee-traveller': guide?.cities, 'espresso-explorer': guide?.cafes, 'explorer-100': guide?.cafes,
  };
  const out = (impossible: boolean) => (impossible ? { out: true as const } : {});
  const counters: [keyof typeof B, number, object?][] = [
    ['bonjour-cafe', 1], // compte créé : premier sticker de toute collection
    ['first-sip', cafeSet.size],
    ['premier-tampon', confirmedSet.size],
    ['jy-retourne', [...confirmedDays.values()].filter((n) => n >= 2).length],
    ['cafe-prefere', Math.max(0, ...confirmedDays.values())],
    ['rebonjour', back || before.has(REBONJOUR) ? 1 : 0],
    ['new-city', cityCount],
    ['three-cities', cityCount],
    ['coffee-traveller', cityCount],
    ['espresso-explorer', cafeSet.size],
    ['explorer-100', cafeSet.size],
    ['tour-liege', distinct(liege.map((v) => v.quartier)), liegeCity],
    ['hors-sentiers', distinct(liege.filter((v) => !centre.includes(v.quartier!)).map((v) => v.cafeId)), liegeCity],
    ['weekend-cafe', distinct(confirmed.filter((v) => isWeekend(v.visitedOn)).map((v) => v.cafeId))],
    ['specialite', distinct(visited.filter((v) => v.tags.includes(BADGE_RULES.specialtyTag)).map((v) => v.cafeId))],
    ['grand-bonheur', reviewed.length],
    ['one-more', reviewed.length],
  ];
  counters.push(...(Object.keys(ECLAIREUR_STICKERS) as (keyof typeof ECLAIREUR_STICKERS)[]).map((k): [keyof typeof B, number, object?] => [k, validated[ECLAIREUR_STICKERS[k][0]], ECLAIREURS ? {} : { out: true }]));
  for (const [k, current, extra] of counters) {
    const { target } = B[k] as { target: number };
    add(k, { current: Math.min(current, target), target }, { ...B[k], ...extra, ...out(target > (cap[k] ?? Infinity)) });
  }

  for (const ref of refs) {
    if (!ref.citySlug || !ref.cafeIds.length) continue;
    const city = { city: ref.cityName ?? ref.citySlug, citySlug: ref.citySlug };
    for (const t of cityTiers(ref.cafeIds.length)) {
      const legend = t.kind === 'local-legend';
      add(`${t.kind}:${ref.citySlug}`, { current: Math.min(inSet(ref.cafeIds, legend ? confirmedSet : cafeSet), t.target), target: t.target }, {
        name: B[t.kind].name, ...city,
        description: legend ? `Les ${t.target} cafés de ${city.city}, visites confirmées sur place.` : `${t.target} cafés de ${city.city}.`,
      });
    }
    const rows = ref.rows;
    const groups = new Map<string, { name: string; description: string; ids: string[] }>();
    const push = (id: string, name: string, description: string, cafeId: string) => {
      const g = groups.get(id) ?? { name, description, ids: [] };
      g.ids.push(cafeId);
      groups.set(id, g);
    };
    for (const r of rows) {
      if (r.quartier) push(`quartier:${ref.citySlug}:${quartierSlug(r.quartier)}`, r.quartier, `Tous les cafés du quartier ${r.quartier}.`, r.id);
      for (const tag of r.tags) {
        const name = BADGE_RULES.themes[tag];
        if (name) push(`theme:${ref.citySlug}:${tag}`, name, `Toutes les adresses « ${name} » de ${city.city}.`, r.id);
      }
    }
    for (const [id, g] of groups) {
      if (g.ids.length >= BADGE_RULES.minGroup) add(id, { current: inSet(g.ids), target: g.ids.length }, { name: g.name, description: g.description, ...city });
    }
    // Carnet complet : tous les timbres de quartier de la ville, acquis (même avant un changement de sélection) ou atteints.
    const quartiers = Object.keys(progress).filter((id) => id.startsWith(`quartier:${ref.citySlug}:`));
    const held = (id: string) => before.has(id) || progress[id].current >= progress[id].target;
    if (quartiers.length) {
      add(`carnet-complet:${ref.citySlug}`, { current: quartiers.filter(held).length, target: quartiers.length }, {
        name: B['carnet-complet'].name, description: `Tous les stickers de quartier de ${city.city}.`, ...city,
      });
    }
  }
  add('hidden-gems', { current: gems ? inSet(gems.cafeIds) : 0, target: B['hidden-gems'].target }, { ...B['hidden-gems'], ...out((gems?.cafeIds.length ?? 0) < B['hidden-gems'].target) });

  const eligible = Object.entries(progress).filter(([, p]) => p.target > 0 && p.current >= p.target).map(([id]) => id);
  const due = eligible.filter((id) => !before.has(id));
  if (!award || !due.length) return { awarded: [...before], newly: [], progress, info, woffees: 0 };
  // Un seul batch D1, donc une transaction : un sticker n'est jamais écrit sans ses woffees. Seules les lignes réellement insérées
  // reviennent : deux évaluations simultanées n'annoncent ni ne paient deux fois.
  const paid = due.filter((id) => !BADGE_RULES.noWoffees.includes(id));
  const [first, ...rest] = [
    ...chunks(due, 25).map((part) => db.insert(userBadges) // 4 paramètres par ligne
      .values(part.map((badgeId) => ({ userId, badgeId, ruleVersion: BADGE_RULES.version, awardedAt: now }))).onConflictDoNothing().returning({ id: userBadges.badgeId })),
    ...chunks(paid, 16).map((part) => creditMany(db, userId, WOFFEE_RULES.badge, 'badge', part)), // 6 paramètres par ligne
  ];
  const rows: ({ id: string } | { amount: number })[] = (await db.batch([first, ...rest])).flat();
  const newly = rows.flatMap((r) => ('id' in r ? r.id : []));
  const woffees = rows.reduce((n, r) => n + ('amount' in r ? r.amount : 0), 0);
  if (newly.length >= 2) await evaluateSecrets(db, userId, now); // Jackpot ! : plusieurs classiques d'un même événement
  return { awarded: [...before, ...due], newly, progress, info, woffees };
}

/** Badges détenus avec leur date (affichage). */
export function listUserBadges(db: Db, userId: string) {
  return db.select().from(userBadges).where(eq(userBadges.userId, userId));
}

