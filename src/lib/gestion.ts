// Espace de gestion de la rédaction : adresses et petits textes. Les modules sont dans src/domain/gestion.ts.
import { slot } from './hours';

export const GESTION = '/fr/profil/gestion/';
export const CONTRIBUTIONS_PATH = `${GESTION}contributions/`;
/** Message d'une action, montré une fois sur l'écran suivant. Un cookie plutôt que l'adresse : personne ne peut y écrire par un lien. */
export const FLASH = 'wc_gestion';
export type Flash = { ok: boolean; text: string };

/** Dates et heures du moteur écrites comme sur les fiches : « 2026-12-24 » → « 24/12/2026 », « 08:00-12:30 » → « 08 h 00–12 h 30 ». */
export const frDates = (s: string) => s.replace(/\b(\d{4})-(\d\d)-(\d\d)\b/g, '$3/$2/$1').replace(/\b(\d\d:\d\d)-(\d\d:\d\d)\b/g, (_, a, b) => slot({ opens: a, closes: b }, 'fr'));
export const when = (d: Date) => d.toLocaleString('fr-BE', { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit', hour12: false, timeZone: 'Europe/Brussels' });
