// Issue 189 : « Comme d’hab ? », phase 1. Le moteur seul : où le membre va d'habitude ce jour-là, à cette heure-ci, et pourquoi.
// Fonctions pures : ni base, ni réseau, ni service d'IA, ni état gardé entre deux appels. Aucune position : pas de GPS, pas de distance, jamais « au plus proche ».
// Seuils, raisons et limites : docs/comme-dhab.md.
import { local, plus, statusAt, weekday, type Times } from './open-status';

export interface Visit { cafeId: string; visitedOn: string; confirmation: 'declared' | 'confirmed'; retro: 'day' | 'month' | 'unknown' | null; drink: string | null; confirmedAt: Date | null; /** Fuseau de la ville du café : l'heure et le jour du passage s'y lisent. Absent : Bruxelles. */ timezone?: string; /** Moment de la saisie : sert seulement à se taire juste après un passage. */ createdAt?: Date | null }
/** Dans l'ordre du guide : c'est lui qui départage une découverte. `times` null : fermé pour un temps. */
export interface Cafe { id: string; quartier: string | null; status: string; times: Times | null; /** Étiquettes sourcées du guide : la seule preuve qu'une boisson est à la carte. */ tags?: string[] }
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
/** L'heure vraie d'un passage : seulement un tampon confirmé le jour même, à l'heure de la ville du café. Une visite notée ou confirmée un autre jour n'en a pas. */
const minute = (v: Visit) => { if (v.confirmation !== 'confirmed' || !v.confirmedAt) return null; const l = local(v.confirmedAt, v.timezone); return l.day === v.visitedOn ? l.min : null; };
/** L'heure qu'il est dans la ville proposée. `cafes` est la liste d'une seule ville, chaque café porte son fuseau ; tous fermés pour un temps : rien à proposer de toute façon. */
const ici = (cafes: Cafe[], now: Date) => local(now, cafes.find((c) => c.times)?.times?.tz);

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
  const { day, min } = ici(cafes, now), wd = weekday(day), byId = new Map(cafes.map((c) => [c.id, c])), byCafe = new Map<string, Visit[]>();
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

/** Les quartiers où le membre passe d'habitude (3 jours distincts au moins), le plus fréquenté d'abord. */
function quartiers(visits: Visit[], cafes: Cafe[], day: string, prefs: Prefs) {
  const byId = new Map(cafes.map((c) => [c.id, c])), days = new Map<string, Set<string>>();
  for (const v of dated(visits, day, prefs)) {
    const q = byId.get(v.cafeId)?.quartier;
    if (q) days.set(q, (days.get(q) ?? new Set()).add(v.visitedOn));
  }
  return [...days].filter(([, d]) => d.size >= MIN_DAYS).map(([q, d]) => [q, [...d].reduce((s, on) => s + weight(day, on), 0)] as const).sort((a, b) => b[1] - a[1]).map(([q]) => q);
}

/** Une adresse jamais visitée, ouverte pour sûr, dans le quartier où le membre passe le plus. Dans l'ordre du guide, jamais au plus proche.
 *  shortcut: `cafes` est la liste d'une seule ville (deux villes peuvent avoir un « Centre »), à regrouper par ville dès qu'il y en a une deuxième. */
export function decouverte(visits: Visit[], cafes: Cafe[], now: Date, prefs: Prefs = {}) {
  if (prefs.off) return null;
  const { day } = ici(cafes, now), seen = new Set(visits.map((v) => v.cafeId));
  for (const quartier of quartiers(visits, cafes, day, prefs)) {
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

export interface Choix { cafeId: string; raison: string }
export interface Intentions { dhab: Suggestion; different: Choix | null; surprise: Choix | null }
// Boisson déclarée → étiquette du guide qui prouve qu'on la sert, et la phrase qui le dit.
// shortcut: seules ces deux boissons ont une étiquette sourcée ; les autres viendront avec la carte relevée (cafes.menu) le jour où la liste la charge.
const A_LA_CARTE: Record<string, [tag: string, texte: string]> = { matcha: ['matcha', 'On y sert du matcha'], filtre: ['filtre', 'On y sert du café filtre'] };

/** Phase 3 (issue 191) : depuis la suggestion, trois envies, trois adresses différentes. Rien sans suggestion. Toutes ouvertes pour sûr, aucune visitée aujourd'hui.
 *  « Un peu différent » : proche de ses goûts, une adresse inédite d'abord (sa boisson à la carte, ou son quartier), sinon une du passeport qui n'est pas une habitude.
 *  « Surprends-moi » : hors de ses habitudes, inédite et hors de son quartier d'abord ; elle tourne avec le jour, dans l'ordre du guide, jamais au hasard ni au plus proche.
 *  Un café où il passe déjà souvent, même un autre jour, n'est ni l'un ni l'autre.
 *  `null` : plus rien à proposer pour cette envie. */
export function intentions(visits: Visit[], cafes: Cafe[], now: Date, prefs: Prefs = {}): Intentions | null {
  const dhab = suggestion(visits, cafes, now, prefs);
  if (!dhab) return null;
  const { day } = ici(cafes, now), seen = new Set(visits.map((v) => v.cafeId)), home = quartiers(visits, cafes, day, prefs), recent = dated(visits, day, prefs);
  // Écartés : la suggestion, tout café où il passe déjà souvent (3 jours en trois mois, quel que soit le jour ou l'heure) et ceux d'aujourd'hui.
  const jours = new Map<string, number>();
  for (const v of recent) jours.set(v.cafeId, (jours.get(v.cafeId) ?? 0) + 1);
  const out = new Set([dhab.cafeId, ...[...jours].filter(([, n]) => n >= MIN_DAYS).map(([id]) => id), ...visits.filter((v) => v.visitedOn === day).map((v) => v.cafeId)]);
  const stable = cafes.filter((c) => !out.has(c.id) && c.status === 'published'), pool = stable.filter((c) => sure(c, day, now)), fresh = pool.filter((c) => !seen.has(c.id)), chez = (c: Cafe) => !!c.quartier && home.includes(c.quartier);
  // Sa boisson : dite au moins deux fois en trois mois, et plus que toute autre.
  const drinks = new Map<string, number>();
  for (const v of recent) if (v.drink && v.drink !== 'autre') drinks.set(v.drink, (drinks.get(v.drink) ?? 0) + 1);
  const [first, second] = [...drinks].sort((a, b) => b[1] - a[1]), gout = first && first[1] >= 2 && first[1] > (second?.[1] ?? 0) ? A_LA_CARTE[first[0]] : undefined;
  const sert = (c: Cafe) => !!gout && !!c.tags?.includes(gout[0]);
  const choix = (c: Cafe | undefined, raison: string): Choix | null => (c ? { cafeId: c.id, raison } : null);
  const different = choix(fresh.find((c) => sert(c) && chez(c)) ?? fresh.find(sert), `Pas encore dans ton passeport. ${gout?.[1]}, comme tu en prends souvent`)
    ?? choix(home.flatMap((q) => fresh.find((c) => c.quartier === q) ?? [])[0], 'Pas encore dans ton passeport, dans ton quartier habituel')
    ?? choix(pool.find((c) => seen.has(c.id) && chez(c)), 'Dans ton passeport, dans ton quartier habituel, mais pas dans tes habitudes');
  // La surprise tourne sur la liste du guide, pas sur ce qui est ouvert à l'instant : elle ne change pas dans la journée parce qu'un autre café ouvre. Le décalage par semaine évite le même café tous les mardis.
  const rest = stable.filter((c) => c.id !== different?.cafeId), d = Math.round(Date.parse(`${day}T12:00:00Z`) / 864e5), turn = d + Math.floor(d / 7);
  const from = (g: Cafe[]) => g.map((_, i) => g[(turn + i) % g.length]).find((c) => sure(c, day, now));
  const s = from(rest.filter((c) => !seen.has(c.id) && !chez(c))) ?? from(rest.filter((c) => !seen.has(c.id))) ?? from(rest);
  const surprise = choix(s, !s || seen.has(s.id) ? 'Dans ton passeport, mais pas dans tes habitudes' : home.length && s.quartier && !chez(s) ? 'Pas encore dans ton passeport, hors de ton quartier habituel' : 'Pas encore dans ton passeport');
  return { dhab, different, surprise };
}
