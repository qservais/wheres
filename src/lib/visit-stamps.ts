// Cachets du journal (port de ui/visit-stamps.js du kit) : rendu seul, ne dit jamais rien du statut de la visite.
// Cadre choisi par hash stable de l'id du café (repli : id de visite), jamais par nom, date, tri ou langue.

const NAMES = ['01-oval', '02-ticket', '03-arch', '04-hex', '05-box', '06-scallop', '07-postcard', '08-pill', '09-rail', '10-flag'] as const;
// Encres du manifest : le vert Cardamome n'est autorisé que dans ces cachets.
const INKS = ['#A72E21', '#2044B8', '#1E4A37', '#2044B8', '#A72E21', '#1E4A37', '#2044B8', '#A72E21', '#1E4A37', '#2044B8'] as const;

export interface VisitStamp {
  file: string;
  ink: string;
  top: string;
  bottom: string;
  /** Valeur de `<time datetime>` ; null si la date est inconnue (pas d'attribut fictif). */
  dateTime: string | null;
  label: string;
  /** Rotation légère du bloc, en degrés, entre -4 et 4. */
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
  const key = cafeId ?? visitId;
  if (key == null) throw new TypeError('Un id de café ou de visite est requis.');
  const hash = stableHash(key);
  const tilt = ((hash >>> 8) % 9) - 4;
  const fr = locale.startsWith('fr');
  const date = parseDateOnly(localDate);
  if (!date) {
    const i = hash % 2;
    return {
      file: `/brand/stamps/${i ? '12-souvenir-ticket' : '11-souvenir-oval'}.svg`, ink: i ? '#1E4A37' : '#A72E21',
      top: 'DATE', bottom: fr ? 'INCONNUE' : 'UNKNOWN', dateTime: null, label: fr ? 'Date inconnue' : 'Unknown date', tilt,
    };
  }
  const i = hash % NAMES.length;
  const fmt = (o: Intl.DateTimeFormatOptions) => new Intl.DateTimeFormat(locale, { ...o, timeZone: 'UTC' }).format(date);
  const month = precision === 'month';
  return {
    file: `/brand/stamps/${NAMES[i]}.svg`, ink: INKS[i],
    top: fmt(month ? { month: 'short' } : { day: '2-digit', month: 'short' }).toLocaleUpperCase(locale),
    bottom: fmt({ year: 'numeric' }),
    dateTime: month ? localDate!.slice(0, 7) : localDate,
    label: fmt(month ? { month: 'long', year: 'numeric' } : { dateStyle: 'long' }),
    tilt,
  };
}
