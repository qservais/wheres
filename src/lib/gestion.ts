// Espace de gestion de la rédaction : adresses et petits textes. Les modules sont dans src/domain/gestion.ts.
import { heure, mins, plage } from './open-status';

export const GESTION = '/fr/profil/gestion/';
export const CONTRIBUTIONS_PATH = `${GESTION}contributions/`;
export const SELECTIONS_PATH = `${GESTION}selections/`;
/** Message d'une action, montré une fois sur l'écran suivant. Un cookie plutôt que l'adresse : personne ne peut y écrire par un lien. */
export const FLASH = 'wc_gestion';
export type Flash = { ok: boolean; text: string };

/** Texte du moteur, écrit pour la rédaction : « 2026-12-24 » → « 24/12/2026 », « lundi : 09:00-12:30 » → « Lundi : 9 h–12 h 30 ». */
export const frDates = (s: string) => s.replace(/^(lun|mar|mercre|jeu|vendre|same|diman)(di|che)\b/, (d) => d[0].toUpperCase() + d.slice(1))
  .replace(/\b(\d{4})-(\d\d)-(\d\d)\b/g, '$3/$2/$1').replace(/\b(\d\d:\d\d)-(\d\d:\d\d)\b/g, (_, a, b) => plage(a, b));
/** « 24 déc., 9 h 05 » */
export const when = (d: Date) => d.toLocaleString('fr-BE', { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit', hour12: false, timeZone: 'Europe/Brussels' }).replace(/\d\d:\d\d$/, (t) => heure(mins(t)));
