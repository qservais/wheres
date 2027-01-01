// « Comme d’hab ? », phase 2 (issue 190) : ce que la page Explorer et sa route partagent. Le moteur reste dans lib/habitudes.
import type { AstroCookies } from 'astro';
import { local, plus } from './open-status';

/** Quand le membre a masqué la suggestion : l'instant (ISO), ou le jour de Bruxelles (AAAA-MM-JJ) écrit jusqu'ici. Elle revient le lendemain. Sur l'appareil, rien en base. */
export const DHAB_COOKIE = 'wc_dhab';
/** Masquée pour aujourd'hui ? Un instant se relit au jour de la ville consultée : le masque tient jusqu'à minuit là-bas, ni rouvert après une demi-heure à Tokyo,
 *  ni prolongé d'une soirée à New York. Un simple jour garde la lecture de Bruxelles, celle qui l'a écrit. */
export function masquee(cookies: Pick<AstroCookies, 'get'>, now: Date, tz?: string) {
  const v = cookies.get(DHAB_COOKIE)?.value ?? '';
  if (DAY.test(v)) return v === local(now).day;
  const at = Date.parse(v);
  return !Number.isNaN(at) && local(new Date(at), tz).day === local(now, tz).day;
}

/** L'heure du rendu. Tests de navigateur seulement (serveur de dev) : le cookie `wc_maintenant` la fige. Retiré du build de production. */
export function clock(cookies: AstroCookies) {
  const fixed = import.meta.env.DEV ? Date.parse(cookies.get('wc_maintenant')?.value ?? '') : NaN;
  return Number.isNaN(fixed) ? new Date() : new Date(fixed);
}

// Phase 4 (issue 192) : le réglage durable et l'espacement. Ses jours restent ceux de Bruxelles : un seul compte par appareil, toutes villes confondues, écrit et relu au même fuseau. Sur l'appareil, dans un cookie illisible par les scripts : rien en base, donc pas de migration.
export const DHAB_PREFS = 'wc_dhab_prefs';
export const IGNORED_MAX = 3; // jours où la suggestion a été vue sans être touchée, avant de se taire
export const QUIET_DAYS = 7; // jours de silence qui suivent

/** `off` : suggestions coupées. `since` : remise à zéro (AAAA-MM-JJ). `streak` : jours vus sans geste. `last` : dernier jour vu. `until` : silence jusqu'à ce jour compris. */
export interface DhabState { off: boolean; since: string; streak: number; last: string; until: string }
const DAY = /^\d{4}-\d{2}-\d{2}$/, day = (s = '') => (DAY.test(s) && !Number.isNaN(Date.parse(s)) ? s : '');

/** Le réglage de ce membre sur cet appareil. Le cookie d'un autre compte ne compte pas : rien ne passe d'un membre au suivant. */
export function readState(cookies: AstroCookies, uid: string): DhabState {
  const [who, off, since, streak, last, until] = (cookies.get(DHAB_PREFS)?.value ?? '').split('|');
  if (who !== uid) return { off: false, since: '', streak: 0, last: '', until: '' };
  return { off: off === '1', since: day(since), streak: Math.min(Math.max(Math.trunc(Number(streak)) || 0, 0), IGNORED_MAX), last: day(last), until: day(until) };
}
export const writeState = (cookies: AstroCookies, url: URL, uid: string, s: DhabState) =>
  cookies.set(DHAB_PREFS, [uid, s.off ? 1 : 0, s.since, s.streak, s.last, s.until].join('|'), { path: '/', maxAge: 365 * 86_400, httpOnly: true, secure: url.protocol === 'https:', sameSite: 'lax' });

/** La suggestion a été à l'écran ce jour-là. Un jour ne compte qu'une fois ; au troisième jour sans geste, elle se tait les sept suivants. */
export function seen(s: DhabState, today: string): DhabState {
  if (s.last === today) return s;
  const streak = s.streak + 1;
  return streak >= IGNORED_MAX ? { ...s, streak: 0, last: today, until: plus(today, QUIET_DAYS) } : { ...s, streak, last: today };
}
/** Un geste sur la suggestion (une envie, la fiche, « Y aller ») : le compte repart, le silence prévu est levé. Avec `today`, ce jour ne sera plus compté comme ignoré. */
export const touched = (s: DhabState, today = s.last): DhabState => ({ ...s, streak: 0, until: '', last: today });
/** En silence : les jours qui suivent le dernier jour vu, jusqu'à `until`. Le jour même, elle reste à l'écran. */
export const quiet = (s: DhabState, today: string) => today > s.last && today <= s.until;

// Phase 5 (issue 193) : « Mes petites manies ». Un réglage à part des suggestions, sur l'appareil lui aussi, lié au membre.
export const MANIES_COOKIE = 'wc_manies';
const flagOff = (name: string) => (cookies: AstroCookies, uid: string) => cookies.get(name)?.value === `${uid}|off`;
const setFlag = (name: string) => (cookies: AstroCookies, url: URL, uid: string, on: boolean) =>
  cookies.set(name, `${uid}|${on ? 'on' : 'off'}`, { path: '/', maxAge: 365 * 86_400, httpOnly: true, secure: url.protocol === 'https:', sameSite: 'lax' });
export const maniesOff = flagOff(MANIES_COOKIE), setManies = setFlag(MANIES_COOKIE);

// Phase 6 (issue 194) : « À deux pas ». Un troisième réglage, à part des deux autres, sur l'appareil lui aussi.
export const PRES_COOKIE = 'wc_pres';
export const presOff = flagOff(PRES_COOKIE), setPres = setFlag(PRES_COOKIE);

/** Les réglages de l'appareil, tels qu'ils arrivent d'un formulaire ; absent = inchangé. `since` : « zero » repart de zéro aujourd'hui, une autre valeur annule. */
export function saveDevice(cookies: AstroCookies, url: URL, uid: string, p: { dhab?: boolean; manies?: boolean; pres?: boolean; since?: string }) {
  let s = readState(cookies, uid);
  // Rallumées : elles reviennent tout de suite, sans attendre la fin d'un silence.
  if (p.dhab !== undefined) s = p.dhab ? (s.off ? touched({ ...s, off: false }) : s) : { ...s, off: true };
  if (p.since !== undefined) s = { ...s, since: p.since === 'zero' ? local(clock(cookies)).day : '' };
  if (p.dhab !== undefined || p.since !== undefined) writeState(cookies, url, uid, s);
  if (p.manies !== undefined) setManies(cookies, url, uid, p.manies);
  if (p.pres !== undefined) setPres(cookies, url, uid, p.pres);
}
export function readDevice(cookies: AstroCookies, uid: string) {
  const s = readState(cookies, uid);
  return { dhab: !s.off, dhabSince: s.since || null, manies: !maniesOff(cookies, uid), pres: !presOff(cookies, uid) };
}
/** Ce que l'Accueil a le droit de proposer sur cet appareil : réglage coupé, suggestion masquée aujourd'hui ou en silence, elle ne se calcule pas. `tz` : fuseau de la ville consultée. */
export function reglages(cookies: AstroCookies, uid: string, now: Date, tz?: string) {
  const s = readState(cookies, uid), today = local(now).day;
  const dite = !s.off && !quiet(s, today), cachee = dite && masquee(cookies, now, tz); // masquée par un geste d'aujourd'hui, et par rien d'autre : elle peut revenir
  return { dhab: dite && !cachee, masquee: cachee, since: s.since || undefined, pres: !presOff(cookies, uid) };
}
