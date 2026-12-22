// Matrices d'encre du journal (kit V8 § 4) : rendu SVG d'un cachet de visite, adapté de stamp-renderer.mjs du kit.
// Serveur uniquement (route /api/stamp/…) : le JSON des 10 matrices (~770 Ko) ne part jamais dans une page ni un bundle client.
// Les fragments SVG viennent du kit, jamais d'un utilisateur ; toutes les chaînes de données sont échappées. Aucune règle, aucun scoring.

export interface StampTemplate {
  id: string;
  frame: string;
  mask: string;
  ink: string;
  rotation: number;
  copy: string;
  slots: { top: number; day: number; year: number; bottom: number; maxWidth: number };
}

const LOCALES = { fr: 'fr-BE', nl: 'nl-BE', en: 'en-GB', es: 'es-ES' } as const;
type Lang = keyof typeof LOCALES;
const CAPTIONS: Record<Lang, Record<string, string>> = {
  fr: { carnet: 'CARNET DE CAFÉS', passage: 'MON PASSAGE', explore: 'CAFÉ EXPLORÉ', voyage: 'CARNET DE VOYAGE', escale: 'ESCALE CAFÉ', club: 'COFFEE CLUB', journal: 'JOURNAL CAFÉ', coffee: 'COFFEE TRIP' },
  nl: { carnet: 'KOFFIEDAGBOEK', passage: 'MIJN BEZOEK', explore: 'KOFFIE ONTDEKT', voyage: 'REISDAGBOEK', escale: 'KOFFIESTOP', club: 'COFFEE CLUB', journal: 'KOFFIEJOURNAAL', coffee: 'COFFEE TRIP' },
  en: { carnet: 'COFFEE PASSPORT', passage: 'MY VISIT', explore: 'COFFEE EXPLORED', voyage: 'TRAVEL JOURNAL', escale: 'COFFEE STOP', club: 'COFFEE CLUB', journal: 'COFFEE JOURNAL', coffee: 'COFFEE TRIP' },
  es: { carnet: 'PASAPORTE CAFÉ', passage: 'MI VISITA', explore: 'CAFÉ EXPLORADO', voyage: 'DIARIO DE VIAJE', escale: 'PARADA CAFÉ', club: 'COFFEE CLUB', journal: 'DIARIO CAFÉ', coffee: 'COFFEE TRIP' },
};
const UNKNOWN: Record<Lang, [string, string]> = { fr: ['DATE', 'INCONNUE'], nl: ['DATUM', 'ONBEKEND'], en: ['DATE', 'UNKNOWN'], es: ['FECHA', 'DESCONOCIDA'] };
/** Encres du kit : Tomate, cobalt, encre. Aucune couleur ne dit qu'une visite est confirmée. */
export const STAMP_INKS = ['#A72E21', '#2044B8', '#1B1714'] as const;

const xml = (s: string) => s.replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&apos;' })[c]!);
function hash(s: string) { let h = 2166136261; for (const c of s) { h ^= c.codePointAt(0)!; h = Math.imul(h, 16777619); } return h >>> 0; }
const langOf = (l: string): Lang => (l in LOCALES ? (l as Lang) : 'fr');

/** Date civile locale du passage (AAAA-MM-JJ, ou AAAA-MM pour un souvenir au mois) → [jour mois, année] ; sinon DATE INCONNUE. */
export function formatStampDate(localDate: string | null | undefined, locale = 'fr'): [string, string] {
  const lang = langOf(locale), loc = LOCALES[lang];
  const month = typeof localDate === 'string' && /^\d{4}-\d{2}$/.test(localDate);
  const day = month ? `${localDate}-01` : localDate;
  if (typeof day !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(day)) return [...UNKNOWN[lang]];
  const date = new Date(`${day}T12:00:00Z`);
  if (Number.isNaN(date.valueOf()) || date.toISOString().slice(0, 10) !== day) return [...UNKNOWN[lang]];
  const top = new Intl.DateTimeFormat(loc, month ? { month: 'short', timeZone: 'UTC' } : { day: '2-digit', month: 'short', timeZone: 'UTC' }).format(date).toLocaleUpperCase(loc);
  return [top, new Intl.DateTimeFormat(loc, { year: 'numeric', timeZone: 'UTC' }).format(date)];
}

/** SVG autonome (servi en <img>, son masque ne peut donc pas entrer en collision avec un autre). Rotation : 0 = posée par la page. */
export function renderStamp(templates: StampTemplate[], o: { templateId: string; ink: string; localDate: string | null; locale?: string; instanceId: string; rotation?: number }): string {
  const t = templates.find((x) => x.id === o.templateId);
  if (!t) throw new Error('Matrice inconnue');
  const lang = langOf(o.locale ?? 'fr');
  const [day, year] = formatStampDate(o.localDate, lang);
  const maskId = `wc-ink-${hash(o.instanceId).toString(36)}`;
  const color = (STAMP_INKS as readonly string[]).includes(o.ink) ? o.ink : t.ink;
  const title = CAPTIONS[lang][t.copy];
  // Date en capitales condensées et grasses ; textLength garde les mois longs et DATE INCONNUE dans la matrice.
  const face = t.id === 'postmark' ? 'DM Mono, Courier New, monospace' : ['box', 'octagon'].includes(t.id) ? 'Arial Narrow, Arial, sans-serif' : 'Barlow Condensed, Arial Narrow, Arial, sans-serif';
  const fit = (text: string, y: number, size: number, weight: number, tracking: number, max = t.slots.maxWidth) =>
    `<text x="180" y="${y}" text-anchor="middle" font-family="${face}" font-weight="${weight}" font-size="${size}" letter-spacing="${tracking}"${text.length * size * 0.69 > max ? ` textLength="${max}" lengthAdjust="spacingAndGlyphs"` : ''}>${xml(text)}</text>`;
  const big = t.id === 'circular';
  const dateMax = big ? 124 : t.id === 'postmark' ? 180 : t.slots.maxWidth; // rond et timbre : la date reste à l'intérieur du cadre
  const group = t.frame + fit(title, t.slots.top, big ? 11 : 13, 700, big ? 0.6 : 1.8, big ? 98 : undefined) + fit(day, t.slots.day, big ? 34 : 43, 800, 0.5, dateMax) + fit(year, t.slots.year, big ? 27 : 33, 800, 1, dateMax) + fit('WHERE’S COFFEE?', t.slots.bottom, 12, 700, 1.6);
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 360 212" role="img" aria-label="${xml(`${day} ${year}`)}"><defs>${t.mask.replaceAll('__MASK__', maskId)}</defs><g transform="rotate(${o.rotation ?? t.rotation} 180 106)" color="${color}" fill="${color}" mask="url(#${maskId})">${group}</g></svg>`;
}
