// Heures affichées, au même format partout. Français : « 09 h 00 » avec des espaces fines insécables ; ailleurs, l'usage de la langue (12 h ou 24 h).
const LOCALES: Record<string, string> = { nl: 'nl-BE', en: 'en-US', es: 'es-ES' };
export const hour = (t: string, lang = 'fr') => (LOCALES[lang]
  ? new Intl.DateTimeFormat(LOCALES[lang], { hour: '2-digit', minute: '2-digit', timeZone: 'UTC' }).format(new Date(`2026-01-01T${t}:00Z`))
  : t.replace(':', '\u202Fh\u202F'));
/** Un créneau. À poser dans un `.slot` (app.css) : il ne se coupe pas, la ligne passe entre deux créneaux. */
export const slot = (s: { opens: string; closes: string }, lang?: string) => `${hour(s.opens, lang)}–${hour(s.closes, lang)}`;
