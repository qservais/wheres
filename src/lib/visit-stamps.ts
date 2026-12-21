// Cachets du journal (kit Coffee Post, visit-stamps/manifest.json) : rendu seul, ne dit jamais rien du statut de la visite.
// Cadre choisi par hash stable de l'id de visite (repli : id du café), jamais par nom, date, tri ou langue.

// Encres et inclinaisons du manifest ; leur encre verte n'est autorisée nulle part ailleurs.
const FRAMES = [
  { id: 'oval', ink: '#A72E21', rotation: -5 },
  { id: 'ticket', ink: '#1E4A37', rotation: 3 },
  { id: 'arch', ink: '#2044B8', rotation: -2 },
  { id: 'square', ink: '#1B1714', rotation: 4 },
  { id: 'flag', ink: '#2044B8', rotation: -3 },
  { id: 'capsule', ink: '#A72E21', rotation: 2 },
] as const;

export interface VisitStamp {
  file: string;
  ink: string;
  top: string;
  bottom: string;
  /** Valeur de `<time datetime>` ; null si la date est inconnue (pas d'attribut fictif). */
  dateTime: string | null;
  label: string;
  /** Rotation du cadre et de la date ensemble, en degrés (manifest ± 1). */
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
  /** Date locale déjà normalisée AAAA-MM-JJ, ou null si inconnue. */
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
  // Cadre traduit du kit V7 pour nl/en/es (sous-dossier) ; fr et toute autre langue gardent le chemin historique.
  const dir = ['nl', 'en', 'es'].find((l) => locale.toLowerCase().startsWith(l));
  const base = { file: `/brand/visit-stamps/${dir ? `${dir}/` : ''}${frame.id}.svg`, ink: frame.ink, tilt: frame.rotation + ((hash >>> 8) % 3) - 1 };
  const fr = locale.startsWith('fr');
  const date = parseDateOnly(localDate);
  if (!date) {
    return { ...base, top: 'DATE', bottom: fr ? 'INCONNUE' : 'UNKNOWN', dateTime: null, label: fr ? 'Date inconnue' : 'Unknown date' };
  }
  const fmt = (o: Intl.DateTimeFormatOptions) => new Intl.DateTimeFormat(locale, { ...o, timeZone: 'UTC' }).format(date);
  const month = precision === 'month';
  return {
    ...base,
    top: fmt(month ? { month: 'short' } : { day: '2-digit', month: 'short' }).toLocaleUpperCase(locale),
    bottom: fmt({ year: 'numeric' }),
    dateTime: month ? localDate!.slice(0, 7) : localDate,
    label: fmt(month ? { month: 'long', year: 'numeric' } : { dateStyle: 'long' }),
  };
}

/** Taille de la ligne jour + mois : 38 dans le cadre de 320, réduite pour qu'un mois long ne déborde jamais. */
export const topFontSize = (top: string) => Math.min(38, Math.floor(196 / (top.length * 0.68)));
