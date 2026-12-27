// « Comme d’hab ? », phase 2 (issue 190) : ce que la page Explorer et sa route partagent. Le moteur reste dans lib/habitudes.
import type { AstroCookies } from 'astro';

/** Le jour (AAAA-MM-JJ, Bruxelles) où le membre a masqué la suggestion : elle revient le lendemain. Sur l'appareil, rien en base. */
export const DHAB_COOKIE = 'wc_dhab';

/** L'heure du rendu. Tests de navigateur seulement (serveur de dev) : le cookie `wc_maintenant` la fige. Retiré du build de production. */
export function clock(cookies: AstroCookies) {
  const fixed = import.meta.env.DEV ? Date.parse(cookies.get('wc_maintenant')?.value ?? '') : NaN;
  return Number.isNaN(fixed) ? new Date() : new Date(fixed);
}
