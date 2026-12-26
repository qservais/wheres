// Prototype privé (issue 150) : une adresse convient-elle pendant tout un créneau ? Les mêmes créneaux que le statut d'ouverture (open-status).
import { heure, mins, plus, slots, weekday, type Times } from './open-status';

/** Ce qu'on peut y faire : sur place, à emporter seulement, boutique seule (pas de boisson servie), ou on ne sait pas. */
export type Service = 'place' | 'emporter' | 'boutique' | null;
export const SERVICE_LABEL = { place: 'Sur place', emporter: 'À emporter seulement', boutique: 'Boutique seule' } as const;
/** `from`/`to` : la plage d'ouverture continue qui contient le créneau, en minutes depuis minuit du jour demandé. */
export type Cover = { ok: 'yes'; from: number; to: number } | { ok: 'no' } | { ok: 'unsure' };

/** Ouvert sans interruption de `start` à `start + dur` (minutes), avec des horaires établis ? Jamais « oui » ni « non » sur un jour incertain qui compte. */
export function covers(t: Times | null, day: string, start: number, dur: number): Cover {
  if (!t) return { ok: 'no' }; // fermé pour un temps
  const end = start + dur, eve = plus(day, -1), next = plus(day, 1);
  const around = [slots(t, eve)?.map(([a, b]) => [a - 1440, b - 1440]), slots(t, day), end > 1440 ? slots(t, next)?.map(([a, b]) => [a + 1440, b + 1440]) : []];
  // Deux plages qui se touchent n'en font qu'une : il ne ferme pas entre les deux.
  const merged: [number, number][] = [];
  for (const [a, b] of around.flatMap((s) => s ?? []).sort((x, y) => x[0] - y[0])) {
    const last = merged.at(-1);
    if (last && a <= last[1]) last[1] = Math.max(last[1], b); else merged.push([a, b]);
  }
  const hit = merged.find(([a, b]) => a <= start && end <= b);
  if (hit) return { ok: 'yes', from: hit[0], to: hit[1] };
  // La veille ne compte que si son service habituel court encore à l'heure demandée (bar ouvert jusqu'à 2 h).
  const eveMatters = !around[0] && t.h.some(([w, o, c]) => w === weekday(eve) && mins(c) <= mins(o) && start < mins(c));
  // Le lendemain ne compte que si une plage établie tient depuis le début jusqu'à minuit : sinon il ferme avant, quoi qu'il annonce ensuite.
  const nextMatters = !around[2] && merged.some(([a, b]) => a <= start && b >= 1440);
  return !around[1] || nextMatters || eveMatters ? { ok: 'unsure' } : { ok: 'no' };
}

/** « de 14 h à 15 h », « de 23 h 30 à 0 h 30 » : l'intervalle complet, toujours. */
export const interval = (start: number, dur: number) => `de ${heure(start)} à ${heure(start + dur)}`;
/** La raison concrète d'une suggestion. Aucune promesse de table libre ni de stock. */
export const reason = (c: { from: number; to: number }) => `Ouvert de ${heure(c.from + 1440)} à ${heure(c.to)} · Pour toute ta pause`; // + 1440 : une plage commencée la veille garde son heure

export interface Candidate { service: Service; times: Times | null }
export interface Ask { day: string; start: number; dur: number; /** Pour s’asseoir, à emporter, ou peu importe. */ mode?: 'assis' | 'emporter' | '' }
export const MAX_PICKS = 3;

/** Jusqu'à trois suggestions, dans l'ordre du guide (jamais « au plus proche », jamais payé), le reste derrière « Tout voir »,
 *  et à part ce qu'on ne peut pas affirmer : horaires à confirmer ce jour-là, ou service inconnu quand le mode compte. */
export function suggest<T extends Candidate>(list: T[], ask: Ask) {
  const fits: { item: T; from: number; to: number }[] = [], unknown: { item: T; why: 'horaires' | 'service' }[] = [];
  for (const item of list) {
    // Une boutique seule ne sert rien ; assis, un comptoir à emporter ne convient pas non plus.
    if (ask.mode && (item.service === 'boutique' || (ask.mode === 'assis' && item.service === 'emporter'))) continue;
    const c = covers(item.times, ask.day, ask.start, ask.dur);
    if (c.ok === 'no') continue;
    if (c.ok === 'unsure') unknown.push({ item, why: 'horaires' });
    else if (ask.mode && item.service === null) unknown.push({ item, why: 'service' });
    else fits.push({ item, from: c.from, to: c.to });
  }
  return { picks: fits.slice(0, MAX_PICKS), more: fits.slice(MAX_PICKS), unknown };
}

/** Lecture des paramètres du prototype : rien d'invalide ne passe, un créneau incomplet ne donne pas de résultat. */
export const DURATIONS = [30, 60, 90, 120];
export function readAsk(sp: URLSearchParams, days: string[]): Ask | null {
  const day = sp.get('jour') ?? '', t = /^([01]\d|2[0-3]):([03]0)$/.exec(sp.get('debut') ?? ''), dur = Number(sp.get('duree')), mode = sp.get('mode');
  if (!days.includes(day) || !t || !DURATIONS.includes(dur)) return null;
  return { day, start: +t[1] * 60 + +t[2], dur, mode: mode === 'assis' || mode === 'emporter' ? mode : '' };
}
