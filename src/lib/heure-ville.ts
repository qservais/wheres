// L'heure d'une ville et l'instant qu'elle désigne. La rédaction écrit « 2 janvier, 8 h » à l'heure de la ville ; la base garde des instants.
export const BRUXELLES = 'Europe/Brussels';
const formats = new Map<string, Intl.DateTimeFormat>();
/** Un fuseau mal écrit en base donne l'heure de Bruxelles, jamais une page en panne ; le contrôle du guide le signale (domain/ops/controle.ts). */
const format = (tz: string): Intl.DateTimeFormat => formats.get(tz) ?? formats.set(tz, !isZone(tz) ? format(BRUXELLES) : new Intl.DateTimeFormat('en-GB', { timeZone: tz, year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', hourCycle: 'h23' })).get(tz)!;

export const isZone = (tz: string) => { try { new Intl.DateTimeFormat('en-GB', { timeZone: tz }); return true; } catch { return false; } };

/** « 2026-12-30T09:05 » : l'heure affichée dans la ville, sous la forme d'un champ datetime-local. */
export function heureLocale(at: Date, tz = BRUXELLES) {
  const p = Object.fromEntries(format(tz).formatToParts(at).map((x) => [x.type, x.value]));
  return `${p.year}-${p.month}-${p.day}T${p.hour}:${p.minute}`;
}

/** `absente` : l'heure sautée au passage à l'heure d'été. `double` : l'heure vécue deux fois à l'automne, la première puis la seconde. */
export type Instant = { kind: 'ok'; at: Date } | { kind: 'absente' } | { kind: 'double'; first: Date; second: Date } | { kind: 'illisible' };

/** L'instant d'une heure locale. Un décalage de fuseau est cherché autour de la date : jamais une table écrite ici. */
export function instantDe(text: string, tz = BRUXELLES): Instant {
  if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(text)) return { kind: 'illisible' };
  const naive = Date.parse(`${text}:00Z`);
  // « 31 février » : Date.parse le refuse ou le déplace selon les moteurs.
  if (Number.isNaN(naive) || new Date(naive).toISOString().slice(0, 16) !== text) return { kind: 'illisible' };
  // Les décalages en vigueur la veille et le lendemain couvrent tout changement d'heure.
  const offsets = new Set([-864e5, 0, 864e5].map((d) => { const at = naive + d; return Date.parse(`${heureLocale(new Date(at), tz)}:00Z`) - at; }));
  const found = [...offsets].map((o) => new Date(naive - o)).filter((at) => heureLocale(at, tz) === text).sort((a, b) => +a - +b);
  if (!found.length) return { kind: 'absente' };
  return found.length === 1 ? { kind: 'ok', at: found[0] } : { kind: 'double', first: found[0], second: found[1] };
}

/** « vendredi 2 janvier à 08:00 » */
export const enClair = (at: Date, tz = BRUXELLES) => `${at.toLocaleDateString('fr-BE', { weekday: 'long', day: 'numeric', month: 'long', timeZone: format(tz).resolvedOptions().timeZone })} à ${heureLocale(at, tz).slice(11)}`;
