// Secret Coffee Club : règles serveur des 14 stickers secrets (catalogue privé dans src/secret/scc).
// Cosmétique seulement : aucun woffee, aucun effet de classement. Jamais révélé avant obtention.
// Visite admissible = visite confirmée sur place (une par café et par jour, index unique existant).
import { and, eq, gte, isNull, lt, sql } from 'drizzle-orm';
import type { Db } from '../db/client';
import { activityDays, cafes, favoriteAdds, reviews, secretStickers, userBadges, visits } from '../db/schema';
import { CROWN_IDS } from '../lib/stickers';
import { SCC, SECRET_STICKERS, type SecretId } from '../secret/scc/catalog';
import { secretExplanation, secretLabel } from '../secret/scc/i18n';

export const TZ = 'Europe/Brussels'; // fuseau de référence du projet (visited_on est déjà un jour civil de Bruxelles)
/** Stickers de départ, exclus du Jackpot (décision de Quentin du 21/12/2026) : sinon toute première visite confirmée le déclencherait. */
export const JACKPOT_EXCLUDED = ['bonjour-cafe', 'first-sip', 'premier-tampon',
  // Les Éclaireurs : attribués par une décision de la rédaction, pas par un passage au café.
  'coup-de-pouce', 'oeil-de-lynx', 'a-la-bonne-heure', 'denicheur-de-pepites', 'paparazzi', 'guide-du-coin', 'eclaireur', 'la-redaction'];

export interface AdmissibleVisit {
  cafeId: string;
  cityId: string;
  quartier: string | null;
  visitedOn: string; // AAAA-MM-JJ, jour civil de Bruxelles
  confirmedAt: Date | null; // null : heure exacte inconnue (visites antérieures au 21/12/2026)
  createdAt: Date;
}
export interface SecretFacts {
  visits: AdmissibleVisit[];
  favoriteFirstAdds: { cafeId: string; firstAddedAt: Date }[];
  reviewedCafes: number; // avis publiés, cafés distincts
  activeDays: string[]; // jours d'activité connectés (AAAA-MM-JJ)
  classicAwards: { badgeId: string; awardedAt: Date }[];
  today: string; // AAAA-MM-JJ à Bruxelles
}

// ── Dates civiles ────────────────────────────────────────────────────────────
const dayNum = (d: string) => Date.UTC(+d.slice(0, 4), +d.slice(5, 7) - 1, +d.slice(8, 10)) / 86_400_000;
const isSunday = (d: string) => new Date(dayNum(d) * 86_400_000).getUTCDay() === 0;
export const addDays = (d: string, n: number) => new Date((dayNum(d) + n) * 86_400_000).toISOString().slice(0, 10);
/** Clé de semaine ISO (lundi→dimanche) : le jeudi de la semaine identifie l'année et la semaine. */
export function isoWeek(d: string): string {
  const n = dayNum(d);
  const dow = (new Date(n * 86_400_000).getUTCDay() + 6) % 7; // lundi = 0
  const thursday = n - dow + 3;
  const y = new Date(thursday * 86_400_000).getUTCFullYear();
  return `${y}-W${Math.floor((thursday - dayNum(`${y}-01-01`)) / 7) + 1}`;
}
/** Jour civil et secondes depuis minuit à Bruxelles (heures d'été/d'hiver gérées par Intl). */
export function localParts(at: Date): { day: string; seconds: number } {
  const p = Object.fromEntries(new Intl.DateTimeFormat('en-GB', {
    timeZone: TZ, year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', second: '2-digit', hourCycle: 'h23',
  }).formatToParts(at).map((x) => [x.type, x.value]));
  return { day: `${p.year}-${p.month}-${p.day}`, seconds: +p.hour * 3600 + +p.minute * 60 + +p.second };
}
export const todayInBrussels = (now = new Date()) => localParts(now).day;

// ── Prédicats (purs, testés un à un) ─────────────────────────────────────────
const sorted = (v: AdmissibleVisit[]) => [...v].sort((a, b) =>
  a.visitedOn.localeCompare(b.visitedOn) || +(a.confirmedAt ?? a.createdAt) - +(b.confirmedAt ?? b.createdAt));
const groupBy = <K, T>(xs: T[], key: (x: T) => K) => {
  const m = new Map<K, T[]>();
  for (const x of xs) m.set(key(x), [...(m.get(key(x)) ?? []), x]);
  return m;
};

export function secretEligibility(f: SecretFacts): Set<SecretId> {
  const out = new Set<SecretId>();
  const v = sorted(f.visits);
  const days = [...new Set(v.map((x) => x.visitedOn))].sort();

  // Mon QG : 5 dates distinctes pour le même café.
  if ([...groupBy(v, (x) => x.cafeId).values()].some((g) => new Set(g.map((x) => x.visitedOn)).size >= 5)) out.add(SCC.monQg);
  // Toujours là : 7 jours d'activité sur les 30 derniers jours calendaires (aujourd'hui inclus).
  const from = dayNum(f.today) - 29;
  if (new Set(f.activeDays.filter((d) => dayNum(d) >= from && dayNum(d) <= dayNum(f.today))).size >= 7) out.add(SCC.toujoursLa);
  // Le revenant : une visite au moins 30 jours après la visite admissible précédente.
  if (days.some((d, i) => i > 0 && dayNum(d) - dayNum(days[i - 1]) >= 30)) out.add(SCC.revenant);
  // Avant la ville / Dernier rayon : heure réelle de confirmation seulement, jamais une heure inventée.
  const timed = v.filter((x) => x.confirmedAt).map((x) => localParts(x.confirmedAt!));
  if (new Set(timed.filter((t) => t.seconds < 9 * 3600 + 30 * 60).map((t) => t.day)).size >= 3) out.add(SCC.avantLaVille);
  if (new Set(timed.filter((t) => t.seconds > 17 * 3600).map((t) => t.day)).size >= 2) out.add(SCC.dernierRayon);
  // Zigzag : 3 quartiers (ville + quartier) dans une même semaine ISO ; sans quartier, la visite ne compte pas.
  const byWeek = groupBy(v.filter((x) => x.quartier), (x) => isoWeek(x.visitedOn));
  if ([...byWeek.values()].some((g) => new Set(g.map((x) => `${x.cityId}|${x.quartier}`)).size >= 3)) out.add(SCC.zigzag);
  // Hors de ma bulle : 2 villes dans une fenêtre glissante de 7 dates calendaires.
  if (days.some((d) => new Set(v.filter((x) => dayNum(x.visitedOn) <= dayNum(d) && dayNum(x.visitedOn) > dayNum(d) - 7).map((x) => x.cityId)).size >= 2)) out.add(SCC.horsDeMaBulle);
  // Coché ! : 3 cafés ajoutés à « À visiter » avant leur première visite admissible.
  const firstVisit = new Map<string, number>();
  for (const x of v) if (!firstVisit.has(x.cafeId)) firstVisit.set(x.cafeId, +(x.confirmedAt ?? x.createdAt));
  if (f.favoriteFirstAdds.filter((a) => firstVisit.has(a.cafeId) && +a.firstAddedAt < firstVisit.get(a.cafeId)!).length >= 3) out.add(SCC.coche);
  // Routine ? Jamais. : 5 visites consécutives, 5 cafés et 5 dates différents (chaque fenêtre = l'état « 5 dernières » à un moment).
  for (let i = 0; i + 5 <= v.length; i++) {
    const w = v.slice(i, i + 5);
    if (new Set(w.map((x) => x.cafeId)).size === 5 && new Set(w.map((x) => x.visitedOn)).size === 5) { out.add(SCC.routine); break; }
  }
  // Le mot juste : 3 avis publiés sur 3 cafés distincts (aucun critère de note ou de ton).
  if (f.reviewedCafes >= 3) out.add(SCC.motJuste);
  // Dimanche Club : 3 dimanches distincts.
  if (days.filter(isSunday).length >= 3) out.add(SCC.dimancheClub);
  // Ping Pong : 4 visites consécutives A→B→A→B sur 4 dates distinctes.
  for (let i = 0; i + 4 <= v.length; i++) {
    const [a, b, c, d] = v.slice(i, i + 4);
    if (a.cafeId !== b.cafeId && a.cafeId === c.cafeId && b.cafeId === d.cafeId && new Set([a, b, c, d].map((x) => x.visitedOn)).size === 4) { out.add(SCC.pingPong); break; }
  }
  // Double escale : 2 cafés différents le même jour.
  if ([...groupBy(v, (x) => x.visitedOn).values()].some((g) => new Set(g.map((x) => x.cafeId)).size >= 2)) out.add(SCC.doubleEscale);
  // Jackpot ! : 2 stickers classiques attribués par le même événement (même instant d'attribution), hors stickers de départ.
  const batches = groupBy(f.classicAwards.filter((a) => ![...JACKPOT_EXCLUDED, ...CROWN_IDS].includes(a.badgeId.split(':')[0])), (a) => +a.awardedAt);
  if ([...batches.values()].some((g) => g.length >= 2)) out.add(SCC.jackpot);
  return out;
}

// ── Base de données ──────────────────────────────────────────────────────────
export async function loadSecretFacts(db: Db, userId: string, now = new Date()): Promise<SecretFacts> {
  const today = todayInBrussels(now);
  const [vs, adds, [rev], act, classic] = await Promise.all([
    db.select({ cafeId: visits.cafeId, cityId: cafes.cityId, quartier: cafes.quartier, visitedOn: visits.visitedOn, confirmedAt: visits.confirmedAt, createdAt: visits.createdAt })
      .from(visits).innerJoin(cafes, eq(cafes.id, visits.cafeId))
      .where(and(eq(visits.userId, userId), eq(visits.confirmation, 'confirmed'))),
    db.select({ cafeId: favoriteAdds.cafeId, firstAddedAt: favoriteAdds.firstAddedAt }).from(favoriteAdds).where(eq(favoriteAdds.userId, userId)),
    db.select({ n: sql<number>`count(distinct ${reviews.cafeId})` }).from(reviews).where(and(eq(reviews.userId, userId), eq(reviews.status, 'published'))),
    db.select({ day: activityDays.day }).from(activityDays).where(and(eq(activityDays.userId, userId), gte(activityDays.day, addDays(today, -29)))),
    db.select({ badgeId: userBadges.badgeId, awardedAt: userBadges.awardedAt }).from(userBadges).where(eq(userBadges.userId, userId)),
  ]);
  return { visits: vs, favoriteFirstAdds: adds, reviewedCafes: rev?.n ?? 0, activeDays: act.map((a) => a.day), classicAwards: classic, today };
}

/**
 * Évalue et attribue les secrets du membre. Idempotent et atomique : la clé (membre, sticker) départage les requêtes
 * simultanées, seules les lignes réellement insérées sont renvoyées (pas de double révélation sur un rejeu).
 */
export async function evaluateSecrets(db: Db, userId: string, now = new Date()): Promise<SecretId[]> {
  const [facts, have] = await Promise.all([
    loadSecretFacts(db, userId, now),
    db.select({ id: secretStickers.stickerId }).from(secretStickers).where(eq(secretStickers.userId, userId)),
  ]);
  const owned = new Set(have.map((h) => h.id));
  const todo = [...secretEligibility(facts)].filter((id) => !owned.has(id));
  if (!todo.length) return [];
  const rows = await db.insert(secretStickers).values(todo.map((stickerId) => ({ userId, stickerId, awardedAt: now })))
    .onConflictDoNothing().returning({ id: secretStickers.stickerId });
  return rows.map((r) => r.id as SecretId);
}

/** Jour d'activité connecté : une ligne par membre et par jour, purge au-delà de 31 jours. Renvoie true au premier passage du jour. */
export async function recordActivityDay(db: Db, userId: string, now = new Date()): Promise<boolean> {
  const day = todayInBrussels(now);
  const ins = await db.insert(activityDays).values({ userId, day }).onConflictDoNothing().returning();
  if (!ins.length) return false;
  await db.delete(activityDays).where(and(eq(activityDays.userId, userId), lt(activityDays.day, addDays(day, -31))));
  return true;
}

/** Stickers secrets du membre (affichage privé du passeport), du plus récent au plus ancien. `label`/`explanation` dans `lang` (fr par défaut). */
export async function mySecrets(db: Db, userId: string, lang?: string) {
  const rows = await db.select().from(secretStickers).where(eq(secretStickers.userId, userId));
  return rows
    .filter((r) => Object.hasOwn(SECRET_STICKERS, r.stickerId))
    .sort((a, b) => +b.awardedAt - +a.awardedAt)
    .map((r) => {
      const s = SECRET_STICKERS[r.stickerId as SecretId];
      const id = r.stickerId as SecretId;
      return { id, name: s.name, message: s.message, label: secretLabel(id, lang), explanation: secretExplanation(id, lang), awardedAt: r.awardedAt, seen: !!r.seenAt };
    });
}

/** Marque comme vues les révélations du membre (ses propres lignes seulement). */
export async function markSecretsSeen(db: Db, userId: string, now = new Date()) {
  await db.update(secretStickers).set({ seenAt: now }).where(and(eq(secretStickers.userId, userId), isNull(secretStickers.seenAt)));
}
