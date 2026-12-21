// Profil public et classement, deux choix séparés. Au classement : les membres qui y participent (ranking_opt_in) avec un pseudo,
// même à profil privé ; seules les visites confirmées comptent. Données publiées : pseudo, rang, cafés confirmés, woffees.
import { and, eq, ne, sql } from 'drizzle-orm';
import type { Db } from '../db/client';
import { cafes, cities, stickerPurchases, user, userBadges, visits } from '../db/schema';
import { credit, WOFFEE_RULES } from './woffees';

export const HANDLE = /^[a-z0-9-]{3,24}$/;
export const RESERVED_HANDLES = new Set(['admin', 'administrateur', 'api', 'wheres', 'coffee', 'wherescoffee', 'wheres-coffee', 'support', 'contact', 'moderateur', 'root', 'staff', 'equipe', 'vous', 'moi', 'me', 'membres', 'classement', 'boutique', 'null', 'undefined']);

export class ProfileError extends Error {
  constructor(public status: 409 | 422, message: string) { super(message); }
}

/** Pseudo normalisé (minuscules) ou ProfileError 422. */
export function validateHandle(raw: string): string {
  const h = raw.trim().toLowerCase();
  if (!HANDLE.test(h)) throw new ProfileError(422, 'Pseudo : 3 à 24 caractères, lettres minuscules, chiffres ou tirets.');
  if (RESERVED_HANDLES.has(h)) throw new ProfileError(422, 'Ce pseudo est réservé.');
  return h;
}

/** Règle pseudo, visibilité et participation au classement. `handle: null` efface le pseudo ; profil public et classement exigent un pseudo. */
export async function updateProfile(db: Db, userId: string, input: { handle?: string | null; profilePublic?: boolean; rankingOptIn?: boolean }) {
  const cur = await db.select({ handle: user.handle, profilePublic: user.profilePublic, rankingOptIn: user.rankingOptIn }).from(user).where(eq(user.id, userId)).get();
  if (!cur) throw new ProfileError(422, 'Compte introuvable.');
  const handle = input.handle === undefined ? cur.handle : input.handle ? validateHandle(input.handle) : null;
  const profilePublic = input.profilePublic ?? cur.profilePublic;
  const rankingOptIn = input.rankingOptIn ?? cur.rankingOptIn;
  if ((profilePublic || rankingOptIn) && !handle) throw new ProfileError(422, 'Choisis un pseudo pour rendre ton profil public ou apparaître au classement.');
  if (handle && handle !== cur.handle && await db.select({ id: user.id }).from(user).where(and(eq(user.handle, handle), ne(user.id, userId))).get()) {
    throw new ProfileError(409, 'Ce pseudo est déjà pris.');
  }
  try {
    await db.update(user).set({ handle, profilePublic, rankingOptIn, updatedAt: new Date() }).where(eq(user.id, userId));
  } catch (e) {
    if (String((e as Error)?.message ?? e).includes('UNIQUE')) throw new ProfileError(409, 'Ce pseudo est déjà pris.'); // course entre deux requêtes
    throw e;
  }
  return { handle, profilePublic, rankingOptIn };
}

/** Profil public par pseudo, ou null s'il est privé ou inconnu (→ 404). Tampons : noms des cafés, sans date. */
export async function publicProfile(db: Db, handle: string) {
  const u = await db.select({ id: user.id, handle: user.handle }).from(user)
    .where(and(eq(user.handle, handle.toLowerCase()), eq(user.profilePublic, true))).get();
  if (!u) return null;
  const [stamps, badges, bought] = await Promise.all([
    db.select({ name: cafes.name, slug: cafes.slug, citySlug: cities.slug, confirmed: sql<number>`max(${visits.confirmation} = 'confirmed')` })
      .from(visits).innerJoin(cafes, eq(cafes.id, visits.cafeId)).innerJoin(cities, eq(cities.id, cafes.cityId))
      .where(eq(visits.userId, u.id)).groupBy(cafes.id).orderBy(cafes.name),
    db.select({ badgeId: userBadges.badgeId }).from(userBadges).where(eq(userBadges.userId, u.id)),
    db.select({ stickerId: stickerPurchases.stickerId }).from(stickerPurchases).where(eq(stickerPurchases.userId, u.id)).orderBy(stickerPurchases.createdAt),
  ]);
  return {
    userId: u.id, // usage serveur (rang, avis), jamais affiché
    handle: u.handle!,
    confirmedCafes: stamps.filter((s) => s.confirmed).length,
    citiesCompleted: badges.filter((b) => b.badgeId.startsWith('local-legend:')).map((b) => b.badgeId.slice('local-legend:'.length)),
    badges: badges.map((b) => b.badgeId),
    shopStickers: bought.map((b) => b.stickerId), // famille « Boutique » : hors badges, hors classement
    stamps: stamps.map(({ name, slug, citySlug, confirmed }) => ({ name, slug, citySlug, confirmed: !!confirmed })),
  };
}

// shortcut: scores recalculés à chaque lecture (sous-requêtes par membre) ; passer à une table de scores ou un cache au-delà de quelques milliers de membres.
const scores = (cityId?: string) => sql`SELECT u.id, u.handle, u.profile_public AS pub, u.ranking_opt_in AS opt,
  (SELECT COUNT(DISTINCT v.cafe_id) FROM visits v JOIN cafes c ON c.id = v.cafe_id
    WHERE v.user_id = u.id AND v.confirmation = 'confirmed' ${cityId ? sql`AND c.city_id = ${cityId}` : sql``}) AS cafes,
  (SELECT COALESCE(SUM(w.amount), 0) FROM woffee_ledger w WHERE w.user_id = u.id) AS woffees
  FROM "user" u`;
const RANKED = sql`opt = 1 AND handle IS NOT NULL AND cafes > 0`;

/** Allowlist publique. `linked` : profil public, seule condition pour un lien vers /membres/. */
export interface LeaderRow { rank: number; handle: string; cafes: number; woffees: number; linked: boolean }

/** Rang par cafés distincts confirmés (dans la ville si cityId), puis par solde de woffees (global). */
export function leaderboard(db: Db, { cityId, limit = 50 }: { cityId?: string; limit?: number } = {}): Promise<LeaderRow[]> {
  return db.all<LeaderRow>(sql`WITH s AS (${scores(cityId)})
    SELECT RANK() OVER (ORDER BY cafes DESC, woffees DESC) AS rank, handle, cafes, woffees, pub AS linked
    FROM s WHERE ${RANKED} ORDER BY rank, handle LIMIT ${Math.min(Math.max(limit, 1), 200)}`)
    .then((rows) => rows.map((r) => ({ ...r, linked: !!r.linked })));
}

/** Ligne « Toi », même hors classement : rang qu'aurait le membre parmi les participants (null sans café confirmé). */
export async function rankOf(db: Db, userId: string, { cityId }: { cityId?: string } = {}) {
  const [r] = await db.all<{ cafes: number; woffees: number; pub: number; opt: number; ahead: number }>(sql`WITH s AS (${scores(cityId)})
    SELECT me.cafes, me.woffees, me.pub, me.opt,
      (SELECT COUNT(*) FROM s o WHERE ${RANKED} AND o.id <> me.id AND (o.cafes > me.cafes OR (o.cafes = me.cafes AND o.woffees > me.woffees))) AS ahead
    FROM s me WHERE me.id = ${userId}`);
  if (!r) return null;
  return { rank: r.cafes > 0 ? r.ahead + 1 : null, cafes: r.cafes, woffees: r.woffees, profilePublic: !!r.pub, rankingOptIn: !!r.opt };
}

// ── Les habitués d'un café (segments façon Strava) ───────────────────────────

export interface RegularRow { rank: number; handle: string; days: number; public: boolean }

/**
 * Habitués d'un café : jours distincts de visite confirmée, à égalité le premier arrivé à ce nombre
 * (dernier jour le plus ancien, puis saisie la plus ancienne). Sont classés les membres avec pseudo qui ont
 * un profil public OU qui participent au classement (profil privé accepté) ; seul un profil public est lié.
 * `me` donne le rang qu'aurait le membre parmi eux, même non listé. Le n°1 porte la Couronne du comptoir.
 */
export async function cafeRegulars(db: Db, cafeId: string, { userId, limit = 10 }: { userId?: string; limit?: number } = {}) {
  const all = await db.all<{ id: string; handle: string | null; pub: number; opt: number; days: number }>(sql`
    SELECT u.id, u.handle, u.profile_public AS pub, u.ranking_opt_in AS opt, COUNT(DISTINCT v.visited_on) AS days
    FROM visits v JOIN "user" u ON u.id = v.user_id
    WHERE v.cafe_id = ${cafeId} AND v.confirmation = 'confirmed'
    GROUP BY u.id ORDER BY days DESC, MAX(v.visited_on) ASC, MAX(v.created_at) ASC, u.id`);
  const listed = (r: (typeof all)[number]) => !!r.handle && (!!r.pub || !!r.opt);
  const ranked = all.filter(listed);
  const rows: RegularRow[] = ranked.slice(0, limit).map((r, i) => ({ rank: i + 1, handle: r.handle!, days: r.days, public: !!r.pub }));
  const mine = userId ? all.find((r) => r.id === userId) : undefined;
  const me = !userId ? null : mine
    ? { rank: all.filter((r) => listed(r) || r.id === userId).indexOf(mine) + 1, days: mine.days, listed: listed(mine) }
    : { rank: null, days: 0, listed: false };
  return { rows, total: ranked.length, crown: ranked[0] ? { userId: ranked[0].id, handle: ranked[0].handle!, days: ranked[0].days, public: !!ranked[0].pub } : null, me };
}

/** Crédite la Couronne du comptoir à son détenteur actuel (+20 une seule fois par café et par membre). Renvoie le gain. */
export async function awardCrown(db: Db, cafeId: string): Promise<{ userId: string; woffees: number } | null> {
  const { crown } = await cafeRegulars(db, cafeId, { limit: 1 });
  return crown ? { userId: crown.userId, woffees: await credit(db, crown.userId, WOFFEE_RULES.crown, 'crown', `crown:${cafeId}`) } : null;
}

/** Cafés dont le membre détient la couronne. */
export async function crownsOf(db: Db, userId: string) {
  const mine = await db.selectDistinct({ id: cafes.id, name: cafes.name, slug: cafes.slug, citySlug: cities.slug })
    .from(visits).innerJoin(cafes, eq(cafes.id, visits.cafeId)).innerJoin(cities, eq(cities.id, cafes.cityId))
    .where(and(eq(visits.userId, userId), eq(visits.confirmation, 'confirmed')));
  const held = await Promise.all(mine.map(async (c) => ((await cafeRegulars(db, c.id, { limit: 1 })).crown?.userId === userId ? c : null)));
  return held.filter((c) => c !== null);
}
