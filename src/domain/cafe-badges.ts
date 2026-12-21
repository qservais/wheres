// Badges éditoriaux des cafés (« Nouveau ! », « Institution », « Chouchou du coin »). Données publiques seulement :
// aucun compteur, aucun membre ni raison interne ne sort d'ici, juste la liste des badges vrais.
import { and, eq, inArray, sql } from 'drizzle-orm';
import type { Db } from '../db/client';
import { cafes, cities } from '../db/schema';

export type CafeBadge = 'new' | 'institution' | 'popular';
/** Ordre d'affichage et priorité : une carte de liste ne montre que le premier. */
export const BADGE_ORDER: CafeBadge[] = ['new', 'institution', 'popular'];
export const BADGE_LABEL: Record<CafeBadge, string> = { new: 'Nouveau !', institution: 'Institution', popular: 'Chouchou du coin' };

const DAY = 86_400_000;
export const NEW_DAYS = 60;
export const POPULAR = { windowDays: 90, minUsers: 5, minCityCafes: 20, topShare: 0.1 } as const;

/** « Nouveau ! » : publié dans le guide depuis moins de 60 jours. Date inconnue → pas de badge. */
export const isNew = (guidePublishedAt: Date | null, now: Date) =>
  guidePublishedAt !== null && guidePublishedAt.getTime() <= now.getTime() && now.getTime() - guidePublishedAt.getTime() < NEW_DAYS * DAY;

export function cafeBadges(c: { guidePublishedAt: Date | null; institutionAt: Date | null }, popular: boolean, now: Date): CafeBadge[] {
  const on: Record<CafeBadge, boolean> = { new: isNew(c.guidePublishedAt, now), institution: c.institutionAt !== null, popular };
  return BADGE_ORDER.filter((b) => on[b]);
}

/**
 * « Chouchou du coin » (pur). signals : (café, membre) admissibles sur la fenêtre, doublons permis (dédupliqués ici).
 * listed : cafés listés du guide, par ville. Une ville sous 20 cafés listés n'attribue rien. Dans une ville assez fournie,
 * le top 10 % (égalités au seuil incluses) gagne, à condition d'avoir au moins 5 membres distincts. Un retrait admin
 * (suppressed) enlève le badge sans libérer de place.
 */
export function popularCafeIdsFrom(signals: { cafeId: string; userId: string }[], listed: { id: string; cityId: string; suppressed: boolean }[]): Set<string> {
  const users = new Map<string, Set<string>>();
  for (const s of signals) users.set(s.cafeId, (users.get(s.cafeId) ?? new Set()).add(s.userId));
  const byCity = Map.groupBy(listed, (c) => c.cityId);
  const out = new Set<string>();
  for (const list of byCity.values()) {
    if (list.length < POPULAR.minCityCafes) continue;
    const score = (id: string) => users.get(id)?.size ?? 0;
    const scores = list.map((c) => score(c.id)).sort((a, b) => b - a);
    const cutoff = Math.max(scores[Math.floor(list.length * POPULAR.topShare) - 1], POPULAR.minUsers);
    for (const c of list) if (!c.suppressed && score(c.id) >= cutoff) out.add(c.id);
  }
  return out;
}

/**
 * Cafés « Chouchou du coin » à `now`, calculés à la demande (pages servies avec s-maxage=300).
 * Signaux : visites confirmées sur place (confirmed_at, ou le jour de visite pour les confirmations d'avant son ajout)
 * et « j'aime » de membres connectés (voter `u:<id>` d'un compte existant). Ni visites déclarées, ni « j'aime » anonymes,
 * ni « À visiter » (une intention, pas une appréciation).
 * shortcut: recalcul à chaque requête, sans stabilisation sur 7 jours ; passer à une table recalculée par le cron quotidien si le volume grandit.
 */
export async function popularCafeIds(db: Db, now = new Date()): Promise<Set<string>> {
  const since = now.getTime() - POPULAR.windowDays * DAY;
  const until = now.getTime();
  const [listed, signals] = await Promise.all([
    db.select({ id: cafes.id, cityId: cafes.cityId, suppressedAt: cafes.popularSuppressedAt }).from(cafes)
      .innerJoin(cities, eq(cities.id, cafes.cityId))
      .where(and(inArray(cafes.status, ['published', 'temp_closed']), eq(cities.status, 'published'))),
    db.all<{ cafeId: string; userId: string }>(sql`
      SELECT cafe_id AS cafeId, user_id AS userId FROM visits
        WHERE confirmation = 'confirmed'
          AND COALESCE(confirmed_at, CAST(strftime('%s', visited_on) AS INTEGER) * 1000) BETWEEN ${since} AND ${until}
      UNION
      SELECT l.cafe_id, u.id FROM cafe_likes l JOIN "user" u ON u.id = substr(l.voter, 3)
        WHERE l.voter LIKE 'u:%' AND l.created_at BETWEEN ${since} AND ${until}`),
  ]);
  return popularCafeIdsFrom(signals, listed.map((c) => ({ id: c.id, cityId: c.cityId, suppressed: c.suppressedAt !== null })));
}
