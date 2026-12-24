// « King du comptoir » : une compétition par adresse et par semaine (lundi 00 h au lundi suivant exclu, Europe/Brussels).
// Un point par membre et par jour civil avec une visite confirmée sur place, daté par l'horloge du serveur (confirmed_at).
// À part de la « Couronne des habitués » permanente (leaderboard.ts) : aucun woffee, aucun bon, aucun effet sur le classement général.
import { desc, eq, inArray, max, sql, type SQL } from 'drizzle-orm';
import { chunks, type Db } from '../db/client';
import { cafes, cities, counterCrowns, countries, crownWeeks, userBadges } from '../db/schema';
import { CROWN_LABELS } from '../lib/sticker-labels';
import { CROWN_IDS, type CrownId } from '../lib/stickers';
import { uiLang } from '../lib/i18n';
import type { BadgeInfo, Progress } from './badges';
import { addDays, localParts, todayInBrussels } from './secret-stickers';
import { monday } from './streak';
import { brusselsMidnight } from './leaderboard';

export const KING_VERSION = 1;
/** Jours minimum pour gagner ; en dessous, la semaine n'a pas de vainqueur. */
export const KING_MIN_DAYS = 2;
/** Victoires (ou semaines, ou adresses) demandées par chaque sticker permanent. */
export const CROWN_TARGETS: Record<CrownId, number> = {
  'king-du-comptoir': 1, 'encore-moi': 2, 'comme-a-la-maison': 4, 'tournee-royale': 3, intouchable: 5, 'legende-locale': 10,
};

export interface KingRow { userId: string; handle: string | null; public: boolean; listed: boolean; points: number; days: string[] }

/**
 * Points d'une semaine, par café, déjà classés : le plus de jours, puis le premier à avoir atteint son total (heure du serveur), puis l'identifiant.
 * `listed` : pseudo, et profil public ou participation au classement (mêmes préférences que « Les habitués »). Seul un membre listé peut gagner.
 */
export async function kingBoards(db: Db, week: string, where?: SQL): Promise<Map<string, KingRow[]>> {
  const rows = await db.all<{ cafe: string; id: string; at: number; handle: string | null; pub: number; opt: number }>(sql`
    SELECT v.cafe_id AS cafe, u.id, v.confirmed_at AS at, u.handle, u.profile_public AS pub, u.ranking_opt_in AS opt
    FROM visits v JOIN "user" u ON u.id = v.user_id
    WHERE v.confirmation = 'confirmed' AND v.confirmed_at >= ${+brusselsMidnight(week)} AND v.confirmed_at < ${+brusselsMidnight(addDays(week, 7))}
      ${where ? sql`AND ${where}` : sql``} ORDER BY v.confirmed_at`);
  const boards = new Map<string, Map<string, KingRow & { reached: number }>>();
  for (const r of rows) {
    const board = boards.get(r.cafe) ?? new Map();
    boards.set(r.cafe, board);
    const m = board.get(r.id) ?? { userId: r.id, handle: r.handle, public: !!r.pub, listed: !!r.handle && !!(r.pub || r.opt), points: 0, days: [], reached: 0 };
    board.set(r.id, m);
    const day = localParts(new Date(r.at)).day;
    if (!m.days.includes(day)) { m.days.push(day); m.points++; m.reached = r.at; } // lignes déjà dans l'ordre : la première du jour fait foi
  }
  return new Map([...boards].map(([cafe, b]) => [cafe, [...b.values()]
    .sort((a, z) => z.points - a.points || a.reached - z.reached || (a.userId < z.userId ? -1 : 1))
    .map(({ reached: _, ...m }) => m)]));
}

/** Avancée vers chaque sticker. `alive` (dernière semaine close) : ne compte que les séries encore en cours ; sans lui, la meilleure série. */
export function crownCounts(won: { cafeId: string; week: string }[], alive?: string): Record<CrownId, number> {
  let streak = 0, same = 0;
  const byCafe = Map.groupBy(won, (c) => c.cafeId);
  for (const list of byCafe.values()) {
    const weeks = list.map((c) => c.week).sort();
    same = Math.max(same, weeks.length);
    let run = 0;
    weeks.forEach((w, i) => {
      run = i && addDays(weeks[i - 1], 7) === w ? run + 1 : 1;
      if (!alive || w === alive) streak = Math.max(streak, run);
    });
  }
  return { 'king-du-comptoir': won.length, 'encore-moi': streak, 'comme-a-la-maison': same, 'tournee-royale': byCafe.size, intouchable: streak, 'legende-locale': won.length };
}

/**
 * Clôt une semaine terminée : les vainqueurs, leurs stickers et la marque de clôture partent dans un seul batch D1 (une transaction).
 * Rejouable : une semaine close n'est jamais recalculée, même si un vainqueur a depuis supprimé son compte ou changé ses préférences.
 */
export async function closeWeek(db: Db, week: string, now = new Date()): Promise<{ crowns: number; stickers: number } | null> {
  if (monday(week) !== week || brusselsMidnight(addDays(week, 7)) > now) throw new Error(`semaine non clôturable : ${week}`);
  if (await db.select().from(crownWeeks).where(eq(crownWeeks.week, week)).get()) return null;
  const won = [...await kingBoards(db, week)].flatMap(([cafeId, board]) => {
    const first = board.find((m) => m.listed);
    return first && first.points >= KING_MIN_DAYS ? [{ cafeId, week, userId: first.userId, points: first.points }] : [];
  });
  const winners = [...new Set(won.map((c) => c.userId))];
  const past = (await Promise.all(chunks(winners).map((ids) => db.select().from(counterCrowns).where(inArray(counterCrowns.userId, ids))))).flat();
  const due = winners.flatMap((userId) => {
    const n = crownCounts([...past, ...won].filter((c) => c.userId === userId));
    return CROWN_IDS.filter((id) => n[id] >= CROWN_TARGETS[id]).map((badgeId) => ({ userId, badgeId, ruleVersion: KING_VERSION, awardedAt: now }));
  });
  const [, ...res] = await db.batch([
    db.insert(crownWeeks).values({ week, closedAt: now }).onConflictDoNothing(),
    ...chunks(won, 25).map((part) => db.insert(counterCrowns).values(part).onConflictDoNothing()),
    ...chunks(due, 25).map((part) => db.insert(userBadges).values(part).onConflictDoNothing().returning({ id: userBadges.badgeId })),
  ]);
  return { crowns: won.length, stickers: res.reduce((n, r) => n + (Array.isArray(r) ? r.length : 0), 0) };
}

/** Chaque nuit : clôt, dans l'ordre, toutes les semaines terminées depuis `from`. Une nuit ratée se rattrape la suivante. */
export async function closeKingWeeks(db: Db, from: string, now = new Date()): Promise<string[]> {
  if (!from) return [];
  const last = await lastClosed(db);
  const done: string[] = [];
  for (let w = last ? addDays(last, 7) : from; brusselsMidnight(addDays(w, 7)) <= now; w = addDays(w, 7)) {
    await closeWeek(db, w, now);
    done.push(w);
  }
  return done;
}
const lastClosed = async (db: Db) => (await db.select({ week: max(crownWeeks.week) }).from(crownWeeks).get())?.week ?? undefined;

/** Ma place dans une course, listé ou non. `need` : jours qu'il manque pour mener ; `late` : il n'en reste plus assez cette semaine. */
function placeOf(board: KingRow[], userId: string, today: string) {
  const mine = board.find((m) => m.userId === userId);
  const ranked = board.filter((m) => m.listed || m === mine);
  const points = mine?.points ?? 0;
  const rival = ranked.find((m) => m !== mine);
  const rank = mine ? ranked.indexOf(mine) + 1 : null;
  const need = Math.max(0, (rank === 1 ? KING_MIN_DAYS : Math.max(KING_MIN_DAYS, (rival?.points ?? 0) + 1)) - points);
  const left = (Date.parse(addDays(monday(today), 7)) - Date.parse(today)) / 86_400_000 - (mine?.days.includes(today) ? 1 : 0);
  return { points, rank, need, late: need > left };
}

/** Fiche café : le titre de la semaine (gagné la semaine d'avant) et la course en cours. Ni jour ni heure de passage n'en sortent. */
export async function cafeKing(db: Db, cafeId: string, { from, userId, now = new Date() }: { from: string; userId?: string; now?: Date }) {
  const today = todayInBrussels(now), week = monday(today), before = addDays(week, -7);
  const [boards, crown, closed, me] = await Promise.all([
    kingBoards(db, week, sql`v.cafe_id = ${cafeId}`),
    db.all<{ userId: string; handle: string | null; pub: number; opt: number; points: number }>(sql`
      SELECT c.user_id AS userId, u.handle, u.profile_public AS pub, u.ranking_opt_in AS opt, c.points FROM counter_crowns c JOIN "user" u ON u.id = c.user_id
      WHERE c.cafe_id = ${cafeId} AND c.week = ${before}`),
    db.select().from(crownWeeks).where(eq(crownWeeks.week, before)).get(),
    userId ? db.all<{ listed: number }>(sql`SELECT (handle IS NOT NULL AND (profile_public OR ranking_opt_in)) AS listed FROM "user" WHERE id = ${userId}`) : [],
  ]);
  const board = boards.get(cafeId) ?? [];
  const [c] = crown;
  // La préférence du moment décide : un vainqueur redevenu discret garde son titre, sans son pseudo.
  const shown = !!c?.handle && !!(c.pub || c.opt);
  return {
    title: c ? { handle: shown ? c.handle : null, public: shown && !!c.pub, points: c.points, mine: c.userId === userId } : null,
    pending: before >= from && !closed,
    rows: board.filter((m) => m.listed).slice(0, 3).map((m, i) => ({ rank: i + 1, handle: m.handle!, points: m.points, public: m.public })),
    me: userId ? { ...placeOf(board, userId, today), listed: !!me[0]?.listed } : null,
  };
}

/** Passeport : mes victoires, mes titres de cette semaine et mes courses en cours. */
export async function myKing(db: Db, userId: string, now = new Date()) {
  const today = todayInBrussels(now), week = monday(today), title = addDays(week, -7);
  const [won, boards, last] = await Promise.all([
    db.select({ cafeId: counterCrowns.cafeId, week: counterCrowns.week, points: counterCrowns.points }).from(counterCrowns).where(eq(counterCrowns.userId, userId)).orderBy(desc(counterCrowns.week)),
    kingBoards(db, week, sql`v.cafe_id IN (SELECT cafe_id FROM visits WHERE user_id = ${userId} AND confirmation = 'confirmed' AND confirmed_at >= ${+brusselsMidnight(week)})`),
    lastClosed(db),
  ]);
  const titles = won.filter((c) => c.week === title);
  const ids = [...new Set([...titles.map((c) => c.cafeId), ...boards.keys()])];
  const places = new Map((await Promise.all(chunks(ids).map((part) => db.select({ id: cafes.id, name: cafes.name, slug: cafes.slug, city: cities.slug, country: countries.slug })
    .from(cafes).innerJoin(cities, eq(cities.id, cafes.cityId)).innerJoin(countries, eq(countries.id, cities.countryId)).where(inArray(cafes.id, part))))).flat()
    .map((p) => [p.id, { name: p.name, path: `${p.country}/${p.city}/${p.slug}/` }]));
  return {
    wins: won.length,
    counts: crownCounts(won, last),
    titles: titles.map((c) => ({ ...places.get(c.cafeId)!, points: c.points })),
    races: [...boards].map(([id, b]) => ({ ...places.get(id)!, ...placeOf(b, userId, today) })).sort((a, b) => a.rank! - b.rank! || b.points - a.points || a.name.localeCompare(b.name, 'fr')),
  };
}

/** Les six stickers, dans la forme lue par la planche. */
export function crownBadges(counts: Record<CrownId, number>, lang?: string) {
  const progress: Record<string, Progress> = {}, info: Record<string, BadgeInfo> = {};
  for (const id of CROWN_IDS) {
    progress[id] = { current: Math.min(counts[id], CROWN_TARGETS[id]), target: CROWN_TARGETS[id] };
    info[id] = { ...CROWN_LABELS[id][uiLang(lang)], family: 'couronne' };
  }
  return { progress, info };
}
