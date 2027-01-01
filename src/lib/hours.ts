// Heures affichées, au même format partout. Français : « 9h », « 9h30 », sans espace (demande de Quentin, 01/01/2027) ; ailleurs, l'usage de la langue (12 h ou 24 h).
const LOCALES: Record<string, string> = { nl: 'nl-BE', en: 'en-US', es: 'es-ES' };
export const hour = (t: string, lang = 'fr') => (LOCALES[lang]
  ? new Intl.DateTimeFormat(LOCALES[lang], { hour: '2-digit', minute: '2-digit', timeZone: 'UTC' }).format(new Date(`2026-01-01T${t}:00Z`))
  : t.replace(/^0(?=\d)/, '').replace(/:(00)?/, 'h'));
/** Un créneau. À poser dans un `.slot` (app.css) : il ne se coupe pas, la ligne passe entre deux créneaux. */
export const slot = (s: { opens: string; closes: string }, lang?: string) => `${hour(s.opens, lang)}–${hour(s.closes, lang)}`;

/** Jours fermés qui se suivent, avec la même note et la même source : une seule ligne « du … au … » (`until` = dernier jour). */
export function groupClosed<T extends { date: string; closed: boolean; note?: string | null; source?: string | null }>(days: T[]): (T & { until?: string })[] {
  const out: (T & { until?: string })[] = [];
  for (const d of days) {
    const last = out.at(-1);
    const next = last && new Date(Date.parse(`${last.until ?? last.date}T12:00:00Z`) + 864e5).toISOString().slice(0, 10);
    if (last?.closed && d.closed && d.date === next && (last.note ?? '') === (d.note ?? '') && (last.source ?? '') === (d.source ?? '')) last.until = d.date;
    else out.push({ ...d });
  }
  return out;
}
