// « Comme d’hab ? », phase 6 (issue 194) : une adresse « À visiter » ou un bon à utiliser, à deux pas.
// Calcul pur, fait sur l'appareil après « Autour de moi » : la position n'en sort pas, et rien ne sonne.
import { haversineMeters, type LatLon } from './geo';
import { statusAt, type Times } from './open-status';

export const PRES_RADIUS_M = 300; // quatre minutes à pied
export const PRES_FRESH_MS = 5 * 60_000; // au-delà, la position lue n'est plus « ici » (elle a pu sortir du cache du navigateur, vieux de 5 min au plus)

/** `bon` : le membre y a un bon à utiliser, sinon l'adresse est dans ses « À visiter ». `ends` : fin du bon (ms), null s'il n'en a pas. `garde` : elle est aussi « À visiter », et le reste quand le bon finit. */
export interface Pres extends LatLon { name: string; href: string; hours: Times | null; bon: boolean; ends: number | null; garde?: boolean }

/** L'adresse à signaler, ou rien : dans le rayon, ouverte pour sûr, bon encore valable. Un bon passe avant une adresse à visiter, puis la plus proche. */
export function presPick(list: Pres[], pos: LatLon, now: Date) {
  return list.map((p) => (p.garde && p.ends !== null && p.ends <= +now ? { ...p, bon: false, ends: null } : p)).map((p) => ({ p, m: haversineMeters(pos, p) }))
    .filter(({ p, m }) => m <= PRES_RADIUS_M && !!p.hours && statusAt(p.hours, now).state === 'open' && (p.ends === null || p.ends > +now))
    .sort((a, b) => Number(b.p.bon) - Number(a.p.bon) || a.m - b.m)[0] ?? null;
}

/** À la porte, « 0 m » ne dit rien. */
export const proche = (m: number) => (m < 20 ? 'tout près' : meters(m));
/** « 120 m », « 1,2 km ». */
export const meters = (m: number) => (m < 1000 ? `${Math.round(m / 10) * 10}\u00A0m` : `${(m / 1000).toFixed(1).replace('.', ',')}\u00A0km`);
