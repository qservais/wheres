// Série de semaines : une semaine (lundi→dimanche, jour civil de Bruxelles) est validée par au moins une visite confirmée sur place.
// Rien n'est stocké : la série se déduit des visites. Seule la prime de palier s'écrit, une fois, dans le journal des woffees.
import { and, eq } from 'drizzle-orm';
import type { Db } from '../db/client';
import { visits } from '../db/schema';
import { addDays, localParts, todayInBrussels } from './secret-stickers';
import { credit, WOFFEE_RULES } from './woffees';

/** Paliers primés (semaines validées d'affilée) : chacun une seule fois par membre (clé streak:<n>). */
export const STREAK_TIERS = [4, 8, 12] as const;
/** Un joker (une semaine vide pardonnée) par tranche de 4 semaines validées de la série en cours. */
export const JOKER_EVERY = 4;

/** Lundi de la semaine d'un jour civil. */
export const monday = (d: string) => addDays(d, -((new Date(`${d}T12:00:00Z`).getUTCDay() + 6) % 7));
const WEEK_MS = 7 * 86_400_000;

/**
 * Série à `today` d'après les jours des visites confirmées (doublons et désordre permis).
 * current : semaines validées d'affilée (les semaines pardonnées ne sont pas comptées) ; la semaine en cours, pas encore validée, ne casse rien.
 * joker : la dernière semaine vide avant la semaine en cours a été pardonnée. thisWeek : visites confirmées de la semaine en cours.
 */
export function weeklyStreak(days: string[], today: string) {
  const now = monday(today);
  const weeks = [...new Set(days.map(monday))].filter((w) => w <= now).sort();
  let run = 0, spent = 0, best = 0, joker = false, prev: string | undefined;
  // Semaines vides entre la dernière validée et `to` : pardonnées s'il reste assez de jokers, sinon la série repart de zéro.
  const bridge = (to: string) => {
    const empty = prev ? (Date.parse(to) - Date.parse(prev)) / WEEK_MS - 1 : 0;
    joker = empty > 0 && empty <= Math.floor(run / JOKER_EVERY) - spent;
    if (joker) spent += empty; else if (empty > 0) run = spent = 0;
  };
  for (const w of weeks) { bridge(w); best = Math.max(best, ++run); prev = w; }
  if (prev !== now) bridge(now);
  return { current: run, best, joker, thisWeek: days.filter((d) => monday(d) === now).length };
}

/**
 * Jour civil où une visite confirmée compte : celui de la confirmation quand il est connu (une date choisie dans la feuille
 * ne fabrique pas une semaine passée), sinon le jour de visite (confirmations d'avant confirmed_at).
 */
export const confirmedDay = (v: { visitedOn: string; confirmedAt: Date | null }) => (v.confirmedAt ? localParts(v.confirmedAt).day : v.visitedOn);

/** Série du membre. `award` (après une visite confirmée) verse la prime des paliers atteints, une seule fois chacun. */
export async function loadStreak(db: Db, userId: string, now = new Date(), { award = false } = {}) {
  const rows = await db.select({ visitedOn: visits.visitedOn, confirmedAt: visits.confirmedAt }).from(visits)
    .where(and(eq(visits.userId, userId), eq(visits.confirmation, 'confirmed')));
  const streak = weeklyStreak(rows.map(confirmedDay), todayInBrussels(now));
  let woffees = 0;
  if (award) for (const t of STREAK_TIERS) if (streak.current >= t) woffees += await credit(db, userId, WOFFEE_RULES.streak, 'streak', `streak:${t}`);
  return { ...streak, woffees };
}
