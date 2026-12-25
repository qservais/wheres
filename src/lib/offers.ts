// Affichage des offres de la boutique et des bons.
import { splitCafeName } from './names';

/** Texte d'offre tel qu'on l'affiche : « -5 % » (toute espace, insécable comprise) devient « −5% ». La base garde sa saisie. */
export const offerText = (s: string) => s.replace(/(\d)\s+%/g, '$1%').replace(/(^|\s)[-–](?=\d+(?:[.,]\d+)?%)/g, '$1−');

/** « The Coffee Liège (Yosh Club) » → « The Coffee Liège · Yosh Club » ; les insécables ne laissent couper qu'après le point. */
export const offerCafe = (name: string) => { const { main, branch } = splitCafeName(name); return branch ? `${main}\u00a0· ${branch.replaceAll(' ', '\u00a0')}` : main; };

export type BonState = 'active' | 'used' | 'expired';
export const bonState = (r: { usedAt: Date | null; endsAt: Date | null }, now = new Date()): BonState =>
  r.usedAt ? 'used' : r.endsAt && r.endsAt <= now ? 'expired' : 'active';

/** Bons encore à utiliser d'une offre. Eux seuls disent qu'on a déjà un bon : le sticker du café, lui, reste après usage. */
export const activeBonsOf = <T extends { offerId: string; usedAt: Date | null; endsAt: Date | null }>(mine: T[], offerId: string, now = new Date()) =>
  mine.filter((r) => r.offerId === offerId && bonState(r, now) === 'active');

const LOCALE: Record<string, string> = { fr: 'fr-BE', nl: 'nl-BE', en: 'en-GB', es: 'es-ES' };
export const bonDay = (d: Date, lang: string) => d.toLocaleDateString(LOCALE[lang] ?? 'fr-BE', { day: 'numeric', month: 'long', year: 'numeric', timeZone: 'Europe/Brussels' });
/** Dernier jour de validité : `ends_at` est l'instant où l'offre cesse, exclu. */
export const lastDay = (endsAt: Date, lang: string) => bonDay(new Date(+endsAt - 1), lang);
