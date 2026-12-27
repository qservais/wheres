// Issue 189 : « Comme d’hab ? », phase 1. Le moteur seul : où le membre va d'habitude ce jour-là, à cette heure-ci, et pourquoi.
// Fonctions pures : ni base, ni réseau, ni service d'IA, ni état gardé entre deux appels. Aucune position : pas de GPS, pas de distance, jamais « au plus proche ».
// Seuils, raisons et limites : docs/comme-dhab.md.
import { local, plus, statusAt, weekday, type Times } from './open-status';

export interface Visit { cafeId: string; visitedOn: string; confirmation: 'declared' | 'confirmed'; retro: 'day' | 'month' | 'unknown' | null; drink: string | null; confirmedAt: Date | null; /** Moment de la saisie : sert seulement à se taire juste après un passage. */ createdAt?: Date | null }
/** Dans l'ordre du guide : c'est lui qui départage une découverte. `times` null : fermé pour un temps. */
export interface Cafe { id: string; quartier: string | null; status: string; times: Times | null }
/** `off` : le membre refuse les suggestions. `since` (AAAA-MM-JJ) : remise à zéro, seules les visites d'après comptent. Le journal n'est jamais touché. */
export interface Prefs { off?: boolean; since?: string }

export const WINDOW = 90; // jours regardés
export const HALF_LIFE = 30; // une visite d'il y a 30 jours pèse moitié moins
export const MIN_DAYS = 3; // jours distincts dans ce café avant de parler d'habitude
export const MIN_MATCH = 2; // dont au moins deux ce jour de la semaine, ou deux à cette heure-ci
export const SLOT = 90; // minutes autour de l'heure qu'il est
export const MARGIN = 0.8; // un second café au-dessus de 80 % du premier : pas d'habitude nette
export const PAUSE = 120; // minutes de silence après un tampon ou une visite notée, où que ce soit

export type Kind = 'jour' | 'creneau' | 'jour+creneau';
export interface Habit { cafeId: string; score: number; kind: Kind; /** Visites qui fondent la raison. */ n: number; raison: string; /** Ce qu'il y prend, s'il l'a dit au moins deux fois et plus que tout le reste. */ boisson: string | null; /** Ouvert maintenant, pour sûr. */ ouvert: boolean }

const age = (day: string, on: string) => Math.round((Date.parse(`${day}T12:00:00Z`) - Date.parse(`${on}T12:00:00Z`)) / 864e5);
const weight = (day: string, on: string) => 0.5 ** (age(day, on) / HALF_LIFE);
const jour = (day: string) => new Intl.DateTimeFormat('fr-BE', { weekday: 'long', timeZone: 'UTC' }).format(new Date(`${day}T12:00:00Z`));
/** L'heure vraie d'un passage : seulement un tampon confirmé le jour même, à l'heure de Bruxelles. Une visite notée ou confirmée un autre jour n'en a pas. */
const minute = (v: Visit) => { if (v.confirmation !== 'confirmed' || !v.confirmedAt) return null; const l = local(v.confirmedAt); return l.day === v.visitedOn ? l.min : null; };

/** Les visites dont la date est vraie, dans la fenêtre, une par café et par jour. Un souvenir au mois ou sans date ne dit ni le jour ni l'heure. */
function dated(visits: Visit[], day: string, prefs: Prefs) {
  const from = plus(day, -WINDOW), kept = new Map<string, Visit>();
  for (const v of visits) {
    if (v.retro === 'month' || v.retro === 'unknown' || v.visitedOn <= from || v.visitedOn > day || (prefs.since && v.visitedOn <= prefs.since)) continue;
    const k = `${v.cafeId} ${v.visitedOn}`;
    if (!kept.has(k) || minute(v) !== null) kept.set(k, v);
  }
  return [...kept.values()];
}

/** Ouvert pour sûr : publié, horaires établis, pas de jour particulier aujourd'hui, et pas à moins d'une demi-heure de la fermeture. */
const sure = (c: Cafe, day: string, now: Date) => c.status === 'published' && !!c.times && !c.times.x.some(([d]) => d === day) && statusAt(c.times, now).state === 'open';

/** Les habitudes qui collent à ce jour ou à cette heure, la plus forte d'abord, ouvertes ou non. */
export function habitudes(visits: Visit[], cafes: Cafe[], now: Date, prefs: Prefs = {}): Habit[] {
  if (prefs.off) return [];
  const { day, min } = local(now), wd = weekday(day), byId = new Map(cafes.map((c) => [c.id, c])), byCafe = new Map<string, Visit[]>();
  for (const v of dated(visits, day, prefs)) byCafe.set(v.cafeId, [...(byCafe.get(v.cafeId) ?? []), v]);
  const out: Habit[] = [];
  for (const [cafeId, list] of byCafe) {
    const c = byId.get(cafeId);
    // Déjà passé aujourd'hui : rien à proposer. Fermé pour de bon ou hors du guide : rien non plus.
    if (!c || c.status !== 'published' || list.length < MIN_DAYS || list.some((v) => v.visitedOn === day)) continue;
    let score = 0, j = 0, h = 0, both = 0;
    const drinks = new Map<string, number>();
    for (const v of list) {
      const m = minute(v), sameDay = weekday(v.visitedOn) === wd, sameSlot = m !== null && Math.abs(m - min) <= SLOT;
      score += weight(day, v.visitedOn) * (+sameDay + +sameSlot); // une visite sans rapport avec ce jour ni cette heure ne pèse rien
      j += +sameDay; h += +sameSlot; both += +(sameDay && sameSlot);
      if (v.drink && v.drink !== 'autre') drinks.set(v.drink, (drinks.get(v.drink) ?? 0) + 1);
    }
    if (j < MIN_MATCH && h < MIN_MATCH) continue;
    const [kind, n]: [Kind, number] = both >= MIN_MATCH ? ['jour+creneau', both] : h >= j ? ['creneau', h] : ['jour', j];
    const raison = kind === 'jour' ? `${n} passages un ${jour(day)} en trois mois` : `${n} tampons ${kind === 'creneau' ? '' : `un ${jour(day)} `}à cette heure-ci en trois mois`;
    const [first, second] = [...drinks].sort((a, b) => b[1] - a[1]);
    out.push({ cafeId, score, kind, n, raison, boisson: first && first[1] >= 2 && first[1] > (second?.[1] ?? 0) ? first[0] : null, ouvert: sure(c, day, now) });
  }
  return out.sort((a, b) => b.score - a.score);
}

/** La suggestion : l'habitude la plus forte parmi les cafés ouverts pour sûr (si l'habituel est fermé, la suivante). Deux cafés ouverts au coude à coude : rien, on n'invente pas. */
export function commeDhab(visits: Visit[], cafes: Cafe[], now: Date, prefs: Prefs = {}) {
  const [first, second] = habitudes(visits, cafes, now, prefs).filter((x) => x.ouvert);
  return first && !(second && second.score > MARGIN * first.score) ? first : null;
}

/** Une adresse jamais visitée, ouverte pour sûr, dans le quartier où le membre passe le plus. Dans l'ordre du guide, jamais au plus proche.
 *  shortcut: `cafes` est la liste d'une seule ville (deux villes peuvent avoir un « Centre »), à regrouper par ville dès qu'il y en a une deuxième. */
export function decouverte(visits: Visit[], cafes: Cafe[], now: Date, prefs: Prefs = {}) {
  if (prefs.off) return null;
  const { day } = local(now), byId = new Map(cafes.map((c) => [c.id, c])), seen = new Set(visits.map((v) => v.cafeId)), days = new Map<string, Set<string>>();
  for (const v of dated(visits, day, prefs)) {
    const q = byId.get(v.cafeId)?.quartier;
    if (q) days.set(q, (days.get(q) ?? new Set()).add(v.visitedOn));
  }
  const ranked = [...days].filter(([, d]) => d.size >= MIN_DAYS).map(([q, d]) => [q, [...d].reduce((s, on) => s + weight(day, on), 0)] as const).sort((a, b) => b[1] - a[1]);
  for (const [quartier] of ranked) {
    const c = cafes.find((x) => x.quartier === quartier && !seen.has(x.id) && sure(x, day, now));
    if (c) return { cafeId: c.id, quartier, raison: 'Pas encore dans ton passeport, dans ton quartier habituel' };
  }
  return null;
}

export interface Suggestion { cafeId: string; raison: string; boisson: string | null; /** L'habituel, quand il n'est pas ouvert pour sûr : la suggestion est alors l'adresse de rechange. */ ferme: string | null }
/** Ce qu'Explorer montre (phase 2, issue 190) : une adresse au plus. Rien sans habitude ce jour ou à cette heure, rien dans les deux heures qui suivent un passage.
 *  Habituel pas ouvert pour sûr : l'habitude suivante, sinon une découverte de son quartier, et on dit lequel est fermé. */
export function suggestion(visits: Visit[], cafes: Cafe[], now: Date, prefs: Prefs = {}): Suggestion | null {
  if (visits.some((v) => { const since = +now - +(v.confirmedAt ?? v.createdAt ?? NaN); return since >= 0 && since < PAUSE * 60_000; })) return null;
  const all = habitudes(visits, cafes, now, prefs), [top] = all;
  if (!top) return null;
  const pick = commeDhab(visits, cafes, now, prefs);
  if (top.ouvert) return pick && { cafeId: pick.cafeId, raison: pick.raison, boisson: pick.boisson, ferme: null };
  // Deux autres habitudes ouvertes au coude à coude : l'historique se contredit, on ne glisse pas une découverte à leur place.
  const alt = pick ?? (all.some((h) => h.ouvert) ? null : decouverte(visits, cafes, now, prefs));
  return alt && { cafeId: alt.cafeId, raison: alt.raison, boisson: 'boisson' in alt ? alt.boisson : null, ferme: top.cafeId };
}
