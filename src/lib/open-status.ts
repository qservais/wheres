// Ouvert, bientôt fermé, fermé ou à confirmer : la même règle au rendu et sur le téléphone, à l'heure de la ville du café, où que soit le téléphone.
import { BRUXELLES, heureLocale } from './heure-ville';
import { slot } from './hours';
import { BELGIQUE, feries } from './jours-feries';

/** h : [jour (0 = lundi), ouvre, ferme]. x : jours particuliers validés [date, ouvre, ferme] ; '' = fermé ce jour, null = horaires non précisés.
 *  tz : fuseau de sa ville, pays : celui de ses fériés (slug). Absents : Bruxelles et la Belgique, la charge utile de Liège n'en porte rien. */
export type Times = { h: [number, string, string][]; x: [string, string | null, string | null][]; tz?: string; pays?: string };
/** Ce qu'une ville ajoute aux horaires de ses cafés : rien en Belgique. */
export const lieuDe = (l?: { timezone: string; countrySlug: string } | null): Pick<Times, 'tz' | 'pays'> => ({ ...(l && l.timezone !== BRUXELLES && { tz: l.timezone }), ...(l && l.countrySlug !== BELGIQUE && { pays: l.countrySlug }) });
export type OpenStatus = { state: 'open' | 'soon' | 'closed' | 'unsure'; text: string; /** Fermé : minutes avant la réouverture, pour choisir entre plusieurs adresses. */ next?: number };
export const SOON_MIN = 30;
const UNSURE: OpenStatus = { state: 'unsure', text: 'Horaires à confirmer' };
const JOURS = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];

/** Le jour civil et les minutes depuis minuit, dans un fuseau. */
export function local(now: Date, tz = BRUXELLES) { const t = heureLocale(now, tz); return { day: t.slice(0, 10), min: mins(t.slice(11)) }; }
export const plus = (day: string, n: number) => new Date(Date.parse(`${day}T12:00:00Z`) + n * 864e5).toISOString().slice(0, 10);
export const weekday = (day: string) => (new Date(`${day}T12:00:00Z`).getUTCDay() + 6) % 7;
export const mins = (t: string) => +t.slice(0, 2) * 60 + +t.slice(3);
export const holiday = (day: string, pays?: string) => feries(Number(day.slice(0, 4)), pays).find(([d]) => d === day)?.[1] ?? null;
/** La seule réserve affichée un jour férié ; vide les autres jours. */
export const holidayNote = (day: string, pays?: string) => { const h = holiday(day, pays); return h ? `${h[0].toUpperCase()}${h.slice(1)} : les horaires habituels sont à vérifier auprès du café.` : ''; };

/** « 18 h », « 18 h 30 » : la ligne d'une carte est courte. */
export const heure = (m: number) => { const h = Math.floor(m / 60) % 24, r = m % 60; return !h && !r ? 'minuit' : `${h}\u202Fh${r ? `\u202F${String(r).padStart(2, '0')}` : ''}`; };
/** « 9 h–12 h 30 » : un créneau aussi court, pour la Gestion et l'espace gérant. */
export const plage = (opens: string, closes: string) => `${heure(mins(opens))}–${heure(mins(closes))}`;

/** Créneaux d'un jour en minutes (au-delà de 1440 : après minuit), ou null si on ne sait pas : horaires absents, ou férié non confirmé. */
export function slots(t: Times, day: string): [number, number][] | null {
  const special = t.x.filter(([d]) => d === day);
  if (special.some(([, o]) => o === '')) return [];
  if (special.some(([, o, c]) => !o || !c)) return null;
  const usual = t.h.filter(([w]) => w === weekday(day));
  if (!special.length && (!t.h.length || (usual.length && holiday(day, t.pays)))) return null;
  return (special.length ? special : usual).map(([, o, c]) => { const a = mins(o!), b = mins(c!); return [a, b <= a ? b + 1440 : b] as [number, number]; }).sort((a, b) => a[0] - b[0]);
}

/** Ouvre-t-il ce jour-là, pour sûr ? Les mêmes créneaux que le statut : un férié non confirmé ou une annonce sans heures ne comptent pas dans « Ouvert aujourd'hui ». */
export const opensOn = (t: Times, day: string) => !!slots(t, day)?.length;

export function statusAt(t: Times, now: Date): OpenStatus {
  const { day, min } = local(now, t.tz), today = slots(t, day);
  // La veille compte encore : un bar ouvert jusqu'à 2 h.
  const near = [...(slots(t, plus(day, -1)) ?? []).map(([a, b]) => [a - 1440, b - 1440]), ...(today ?? []), ...(slots(t, plus(day, 1)) ?? []).map(([a, b]) => [a + 1440, b + 1440])];
  let end = near.find(([a, b]) => a <= min && min < b)?.[1];
  if (end !== undefined) {
    for (const [a, b] of near) if (a <= end && b > end) end = b; // deux créneaux qui se touchent : il ne ferme pas entre les deux
    return end - min <= SOON_MIN ? { state: 'soon', text: `Ferme dans ${end - min} min` } : { state: 'open', text: `Ouvert jusqu’à ${heure(end)}` };
  }
  if (!today) return UNSURE;
  // Nuit d'un férié non confirmé : on ne sait pas si le créneau de la veille court encore.
  const eve = plus(day, -1);
  if (!slots(t, eve) && t.h.some(([w, o, c]) => w === weekday(eve) && mins(c) <= mins(o) && min < mins(c))) return UNSURE;
  const later = today.find(([a]) => a > min);
  if (later) return { state: 'closed', text: `Fermé · Rouvre à ${heure(later[0])}`, next: later[0] - min };
  for (let n = 1; n <= 7; n++) {
    const d = plus(day, n), s = slots(t, d);
    if (!s) break; // jour incertain : on n'annonce rien au-delà
    if (s.length) return { state: 'closed', text: n === 1 ? `Fermé · Rouvre demain à ${heure(s[0][0])}` : `Fermé · Rouvre ${JOURS[weekday(d)]}`, next: n * 1440 + s[0][0] - min };
  }
  return { state: 'closed', text: 'Fermé' };
}
/** À l'écran : « Fermé · » ne reste pas seul en bout de ligne. */
export const insecable = (text: string) => text.replace(' · ', '\u00A0·\u00A0');
/** « dimanche 27 décembre » */
export const longDate = (day: string) => new Date(`${day}T12:00:00Z`).toLocaleDateString('fr-BE', { weekday: 'long', day: 'numeric', month: 'long', timeZone: 'UTC' });
/** Fiche café : ce que ce jour a d'inhabituel, à lire avant de partir. `detail` : la date. `more` : les créneaux annoncés ou la reprise quand elle est connue, sur sa propre ligne. */
export interface TodayNotice { day: string; kind: 'closed' | 'unsure' | 'special'; text: string; detail: string; more: string }
/** Null un jour comme les autres : ni annonce du café pour ce jour, ni férié resté sans confirmation. Une reprise inconnue n'est pas devinée. */
export function todayNotice(t: Times, now: Date): TodayNotice | null {
  const { day } = local(now, t.tz), s = slots(t, day);
  if (!t.x.some(([d]) => d === day) && !(s === null && t.h.length)) return null;
  const date = longDate(day);
  const say = (kind: TodayNotice['kind'], text: string, more = ''): TodayNotice => ({ day, kind, text, detail: date, more });
  if (!s) return say('unsure', 'Horaires à confirmer aujourd’hui');
  if (s.length) return say('special', 'Horaires particuliers aujourd’hui', s.map(([a, b]) => slot({ opens: hhmm(a), closes: hhmm(b) })).join(', '));
  const st = statusAt(t, now); // « Fermé · Rouvre demain à 9 h » : la suite seulement si le calcul la connaît
  // Après minuit, le service de la veille court encore : pas de « fermé » tant qu'il est ouvert.
  // shortcut: la fiche ne reçoit pas l'annonce de la veille (getCafe, date >= aujourd'hui) ; à passer à packTimes si un café ferme après minuit deux jours annoncés de suite.
  if (isOpen(st)) return null;
  return say('closed', 'Fermé aujourd’hui', st.state === 'closed' ? st.text.split(' · ')[1] : '');
}
export const isOpen = (s: OpenStatus) => s.state === 'open' || s.state === 'soon';
/** Ligne de disponibilité : l'état en gras, puis la suite (« Fermé » + « Rouvre demain à 8 h 30 », « Ouvert » + « jusqu’à 18 h »). Même calcul, découpé. */
export function statusParts(s: OpenStatus): [lead: string, rest: string] {
  if (s.state === 'soon') return ['Ouvert', s.text];
  if (s.state === 'open') return ['Ouvert', s.text.replace(/^Ouvert\s*/, '')];
  const [lead, ...rest] = s.text.split(' · ');
  return [lead, rest.join(' · ')];
}
export const TEMP_CLOSED: OpenStatus = { state: 'closed', text: 'Temporairement fermé' };
/** Ligne de disponibilité d'un café fermé pour un temps ou pour de bon : figée, sans calcul. Les mêmes mots sur la fiche web et dans le contrat de l'app. */
export const FIXED_OPEN = {
  temp_closed: { state: 'closed', lead: 'Temporairement fermé', rest: 'Vérifie qu’il a rouvert avant de te déplacer.' },
  closed: { state: 'closed', lead: 'Définitivement fermé', rest: 'Cette fiche reste en ligne pour mémoire.' },
} as const;

/** Plusieurs adresses sur une ligne : combien sont ouvertes, sinon la première qui rouvre. */
export function groupStatus(list: OpenStatus[]): OpenStatus {
  if (list.every((s) => s.text === list[0].text)) return list[0];
  const open = list.filter(isOpen), n = open.length;
  if (n && open.every((s) => s.state === 'soon')) return { state: 'soon', text: 'Bientôt fermé' };
  if (n) return { state: 'open', text: n === list.length ? `${n} adresses ouvertes` : `${n} adresse${n > 1 ? 's' : ''} ouverte${n > 1 ? 's' : ''} sur ${list.length}` };
  return list.some((s) => s.state === 'unsure') ? UNSURE : list.reduce((a, b) => ((b.next ?? Infinity) < (a.next ?? Infinity) ? b : a));
}

/** Filtre « ouvre demain » : posé seulement par « Voir demain », jamais deviné. Se filtre comme « ouvert » et « maintenant », ne s'affiche pas parmi les pictos. */
export const TOMORROW_TAG = 'demain';
/** La pastille porte sa date : « demain » change à minuit, on doit le lire. */
export const tomorrowLabel = (today: string) => `Ouvert demain (${longDate(plus(today, 1))})`;
/** Les critères en cours, reportés à demain : « maintenant » et « ouvert aujourd'hui » n'y ont plus de sens, le reste (mot, envies, tri) est gardé. */
export function tomorrowSearch(search: string | URLSearchParams) {
  const sp = new URLSearchParams(search), tags = sp.getAll('tag').filter((t) => !['maintenant', 'ouvert', TOMORROW_TAG].includes(t));
  sp.delete('tag');
  for (const t of [...tags, TOMORROW_TAG]) sp.append('tag', t);
  return `?${sp}`;
}

/** « Ouvert maintenant » ne garde personne alors que la sélection existe : la première réouverture établie parmi `list`, les adresses à confirmer,
 *  et combien ouvrent demain pour sûr, au jour de leur ville (`list` : une seule ville). Une adresse incertaine ne donne jamais d'heure : `first` peut manquer sans que tout soit fermé. */
export function nextOpening<T>(list: { item: T; times: Times | null }[], now: Date) {
  const { day } = local(now, list.find((x) => x.times)?.times?.tz), tomorrow = plus(day, 1);
  let first: { item: T; text: string; next: number } | undefined, unsure = 0, demain = 0;
  for (const { item, times } of list) {
    if (!times) continue; // fermé pour un temps
    const s = statusAt(times, now);
    if (s.state === 'unsure') unsure++;
    else if (s.next !== undefined) { if (!first || s.next < first.next) first = { item, text: s.text.split(' · ')[1], next: s.next }; }
    // Fermé sans reprise annoncée parce qu'un jour à venir est incertain (veille de férié) : à confirmer, pas fermé.
    else if (s.state === 'closed' && [1, 2, 3, 4, 5, 6, 7].some((n) => slots(times, plus(day, n)) === null)) unsure++;
    if (opensOn(times, tomorrow)) demain++;
  }
  return { first, unsure, tomorrow, demain };
}
/** Les phrases de cet état, les mêmes au rendu et sur le téléphone : `lead`, le nom du café (lien), puis `when`. `tomorrow` vide : personne n'ouvre demain pour sûr. */
export function lateText(r: { first?: { text: string }; unsure: number; tomorrow: string; demain: number }) {
  const more = (n: number) => `Horaires à confirmer pour ${n} ${r.first ? 'autre' : 'café'}${n > 1 ? 's' : ''}${r.first ? ` café${n > 1 ? 's' : ''}` : ''}.`;
  return {
    lead: r.first ? 'Prochaine ouverture connue : ' : `On ne connaît pas encore la prochaine ouverture.${r.unsure ? ` ${more(r.unsure)}` : ''}`,
    when: r.first ? `, ${r.first.text[0].toLowerCase()}${r.first.text.slice(1)}.${r.unsure ? ` ${more(r.unsure)}` : ''}` : '',
    tomorrow: r.demain ? `Voir demain, ${longDate(r.tomorrow)}` : '',
  };
}

export type DayGroup = 'now' | 'later' | 'open' | 'closed' | 'unsure';
/** `slots` : créneaux du jour (vide si fermé ou inconnu). `announced` : le café a annoncé ce jour lui-même (jour particulier validé). */
export interface DayLine { group: DayGroup; text: string; slots: { opens: string; closes: string }[]; announced: boolean }
const hhmm = (m: number) => `${String(Math.floor(m / 60) % 24).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`;

/** Un café, un jour entier, avec la même lecture que statusAt. Aujourd'hui (`now` tombe ce jour-là) : ouvert maintenant, ouvre plus tard ou fermé ;
 *  un autre jour : ouvre ou fermé. Jamais « fermé » quand on ne sait pas. `t` null : fermé pour un temps. */
export function dayLine(t: Times | null, day: string, now?: Date): DayLine {
  if (!t) return { group: 'closed', text: TEMP_CLOSED.text, slots: [], announced: false };
  const s = slots(t, day), announced = t.x.some(([d]) => d === day);
  const line = (group: DayGroup, text: string): DayLine => ({ group, text, slots: (s ?? []).map(([a, b]) => ({ opens: hhmm(a), closes: hhmm(b) })), announced });
  const at = now && local(now, t.tz);
  if (at?.day === day) {
    const st = statusAt(t, now!), later = s?.find(([a]) => a > at.min);
    if (isOpen(st)) return line('now', st.text);
    // Nuit qui suit un férié non confirmé : seul le créneau de la veille est incertain, ceux du jour sont connus.
    if (st.state === 'unsure' && !later) return line('unsure', st.text);
    return later ? line('later', `Ouvre à ${heure(later[0])}`) : line('closed', s?.length ? 'Fermé pour aujourd’hui' : 'Fermé aujourd’hui');
  }
  return !s ? line('unsure', UNSURE.text) : line(s.length ? 'open' : 'closed', s.length ? '' : 'Fermé');
}

/** Coffee Tour : parmi les adresses pas encore au passeport, combien n'ouvriront plus aujourd'hui. Même lecture que dayLine : une adresse qui ouvre
 *  plus tard, ou aux horaires à confirmer, n'alerte pas. `times` null : fermé pour un temps. */
export function tourClosed(list: { seen: boolean; times: Times | null }[], now: Date) {
  const left = list.filter((c) => !c.seen);
  return { left: left.length, closed: left.filter((c) => dayLine(c.times, local(now, c.times?.tz).day, now).group === 'closed').length };
}
/** Ce que « Commencer » dit avant de partir ; vide si rien n'empêche de finir le tour aujourd'hui. */
export function tourWarning({ left, closed }: { left: number; closed: number }) {
  if (!closed) return '';
  if (closed < left) return `${closed > 1 ? `${closed} adresses du tour sont fermées` : 'Une adresse du tour est fermée'} pour aujourd’hui. Tu peux commencer et finir une autre fois.`;
  return closed > 1 ? 'Toutes les adresses qui te restent sont fermées pour aujourd’hui. Tu peux commencer et les visiter une autre fois.' : 'L’adresse qui te reste est fermée pour aujourd’hui. Tu peux commencer et la visiter une autre fois.';
}

/** Les jours qu'on propose : aujourd'hui, les six suivants, puis les fériés du pays dans les `ahead` jours à venir. Un jour passé n'y est plus. */
export function dayChoices(today: string, ahead = 60, pays?: string): { day: string; holiday: string | null }[] {
  const week = Array.from({ length: 7 }, (_, n) => plus(today, n)), y = Number(today.slice(0, 4));
  const next = [...feries(y, pays), ...feries(y + 1, pays)].map(([d]) => d).filter((d) => d > week[6] && d <= plus(today, ahead));
  return [...week, ...next].map((day) => ({ day, holiday: holiday(day, pays) }));
}
