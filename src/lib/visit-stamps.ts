// Cachets du journal (kit V8 § 4, matrices d'encre) : rendu seul, ne dit jamais rien du statut de la visite.
// Matrice choisie par hash stable de l'id de visite (repli : id du café), jamais par nom, date, tri ou langue.
// L'image vient de /api/stamp/<matrice>.<encre>.<date>.<langue>.svg (src/pages/api/stamp) : SVG mis en cache, pas d'inline répété.

// Correspondance stable avec les 6 cadres V7 (même hash % 6, même ordre) : chaque ancien cadre a sa matrice V8.
// Encre du cadre d'origine (index dans STAMP_INKS : 0 Tomate, 1 cobalt, 2 encre) ; l'ancien ticket vert passe à l'encre.
const FRAMES = [
  { id: 'oval', ink: 0, rotation: -5 }, // oval
  { id: 'ticket', ink: 2, rotation: 3 }, // ticket
  { id: 'arch', ink: 1, rotation: -2 }, // arch
  { id: 'box', ink: 2, rotation: 4 }, // square
  { id: 'flag', ink: 1, rotation: -3 }, // flag
  { id: 'roundrect', ink: 0, rotation: 2 }, // capsule
] as const;
export const STAMP_MATRICES: readonly string[] = ['oval', 'box', 'ticket', 'arch', 'lozenge', 'flag', 'postmark', 'roundrect', 'octagon', 'circular'];

export interface VisitStamp {
  /** URL du SVG (matrice, encre, date locale, langue). */
  src: string;
  matrix: string;
  /** Valeur de `<time datetime>` ; null si la date est inconnue (pas d'attribut fictif). */
  dateTime: string | null;
  label: string;
  /** Inclinaison posée par la page, en degrés (cadre V7 ± 1). */
  tilt: number;
}

/** FNV-1a 32 bits. */
export function stableHash(value: string): number {
  let hash = 2166136261;
  for (const c of value) {
    hash ^= c.codePointAt(0)!;
    hash = Math.imul(hash, 16777619);
  }
  return hash >>> 0;
}

/** Date civile AAAA-MM-JJ, à midi UTC pour qu'aucun fuseau ne la décale d'un jour. Null si absente ou impossible (2026-02-29). */
export function parseDateOnly(value: unknown): Date | null {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value)) return null;
  const d = new Date(`${value}T12:00:00Z`);
  return Number.isNaN(d.valueOf()) || d.toISOString().slice(0, 10) !== value ? null : d;
}

interface StampInput {
  cafeId?: string | null;
  visitId?: string | null;
  /** Date locale du passage (jour civil de Bruxelles, `visited_on`) AAAA-MM-JJ, ou null si inconnue. */
  localDate: string | null;
  /** « month » : souvenir au mois près, le jour stocké (1er) n'est pas affiché. */
  precision?: 'day' | 'month';
  locale?: string;
}

export function getStamp({ cafeId, visitId, localDate, precision = 'day', locale = 'fr-BE' }: StampInput): VisitStamp {
  const key = visitId ?? cafeId;
  if (key == null) throw new TypeError('Un id de visite ou de café est requis.');
  const hash = stableHash(key);
  const frame = FRAMES[hash % FRAMES.length];
  const lang = ['nl', 'en', 'es'].find((l) => locale.toLowerCase().startsWith(l)) ?? 'fr';
  const date = parseDateOnly(localDate);
  const month = precision === 'month';
  const dateKey = date ? (month ? localDate!.slice(0, 7) : localDate!) : 'x';
  const base = { src: `/api/stamp/${frame.id}.${frame.ink}.${dateKey}.${lang}.svg`, matrix: frame.id, tilt: frame.rotation + ((hash >>> 8) % 3) - 1 };
  if (!date) return { ...base, dateTime: null, label: lang === 'fr' ? 'Date inconnue' : 'Unknown date' };
  const fmt = (o: Intl.DateTimeFormatOptions) => new Intl.DateTimeFormat(locale, { ...o, timeZone: 'UTC' }).format(date);
  return { ...base, dateTime: dateKey, label: fmt(month ? { month: 'long', year: 'numeric' } : { dateStyle: 'long' }) };
}
