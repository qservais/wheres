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

/** Minuit en Belgique ce jour-là (AAAA-MM-JJ), `plus` jours après, changement d'heure compris. */
export function brusselsMidnight(day: string, plus = 0): number {
  const at = Date.parse(`${day}T00:00:00Z`) + plus * 86_400_000;
  return at - Number(new Intl.DateTimeFormat('en-GB', { timeZone: 'Europe/Brussels', hour: '2-digit', hourCycle: 'h23' }).format(at)) * 3_600_000;
}

export type OfferRules = { endsAt: Date | null; validityDays: number | null; cooldownDays: number | null; once: boolean };
/** Dates d'un bon échangé maintenant. Jours entiers : pris le 25 pour 30 jours, il sert jusqu'au 24 compris et se reprend dès le 25. */
export function bonDates(o: OfferRules, now = new Date()) {
  const today = now.toLocaleDateString('en-CA', { timeZone: 'Europe/Brussels' });
  const after = (days: number) => new Date(brusselsMidnight(today, days + 1));
  return { expiresAt: o.validityDays ? after(o.validityDays) : o.endsAt, againAt: o.cooldownDays && !o.once ? after(o.cooldownDays) : null };
}
/** L'offre limite les reprises : un seul bon à utiliser à la fois. */
export const isLimited = (o: OfferRules) => o.once || o.cooldownDays !== null;
/** Ce qui empêche de reprendre un bon, hors bon encore à utiliser : `never` (une seule fois, ou vente finie d'ici là), une date, ou null. */
export function retakeAt(o: OfferRules, mine: { againAt: Date | null }[], now = new Date()): Date | 'never' | null {
  if (o.once && mine.length) return 'never';
  const last = Math.max(0, ...mine.map((r) => +(r.againAt ?? 0)));
  if (last <= +now) return null;
  return o.endsAt && last >= +o.endsAt ? 'never' : new Date(last); // la vente s'arrête avant : aucune date à promettre
}

/** Où en est une offre pour ce membre (`solde` null : invité). `state` dit la seule chose à montrer ; `bons` : ceux encore à utiliser. */
export function offerState(o: OfferRules & { id: string; cost: number; stock: number }, mine: { id: string; offerId: string; usedAt: Date | null; endsAt: Date | null; againAt: Date | null }[], solde: number | null, now = new Date()) {
  const bons = activeBonsOf(mine, o.id, now), limited = isLimited(o), held = limited && bons.length > 0;
  const again = held ? null : retakeAt(o, mine.filter((r) => r.offerId === o.id), now);
  const missing = solde === null ? 0 : Math.max(0, o.cost - solde);
  const state = held ? 'held' : again === 'never' ? 'once_done' : again ? 'later' : o.stock <= 0 ? 'sold_out' : missing ? 'missing' : solde === null ? 'guest' : 'available';
  return { state, bons, limited, again, missing } as const;
}

const LOCALE: Record<string, string> = { fr: 'fr-BE', nl: 'nl-BE', en: 'en-GB', es: 'es-ES' };
export const bonDay = (d: Date, lang: string) => d.toLocaleDateString(LOCALE[lang] ?? 'fr-BE', { day: 'numeric', month: 'long', year: 'numeric', timeZone: 'Europe/Brussels' });
/** Dernier jour de validité ou de vente : la fin est l'instant où ça cesse, exclu. */
export const lastDay = (endsAt: Date, lang: string) => bonDay(new Date(+endsAt - 1), lang);
/** Le jour civil belge d'un instant (AAAA-MM-JJ), et le dernier jour d'une fin exclue : ce que lisent les apps. */
export const civilDay = (d: Date) => d.toLocaleDateString('en-CA', { timeZone: 'Europe/Brussels' });
export const lastCivilDay = (endsAt: Date | null) => endsAt && civilDay(new Date(+endsAt - 1));
