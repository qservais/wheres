// Heures et dates saisies à la main. Les champs natifs suivent la langue de l'appareil (« 08:00 AM », « mm/dd/yyyy ») : ici, c'est celle de la page.
import { hour } from './hours';

/** « 8h30 », « 830 », « 8:30 », « 8:30 PM » → « 08:30 ». Le reste ressort tel quel : la validation le refusera. */
export function toTime(v: string): string {
  const m = /^\s*(\d{1,2}?)\s*[:h.\s]?\s*([0-5]\d)?\s*h?\s*([ap])?\.?m?\.?\s*$/i.exec(v);
  if (!m) return v.trim();
  let h = Number(m[1]);
  const half = m[3]?.toLowerCase();
  if (half && (h < 1 || h > 12)) return v.trim();
  if (half) h = (h % 12) + (half === 'p' ? 12 : 0);
  return h > 23 ? v.trim() : `${String(h).padStart(2, '0')}:${m[2] ?? '00'}`;
}
/** L'heure telle qu'on l'écrit dans un champ : 24 h partout, sauf en anglais, comme sur les fiches. */
export const timeText = (t: string, lang = 'fr') => (lang === 'en' && /^\d\d:\d\d$/.test(t) ? hour(t, 'en') : t);

/** Date d'un formulaire : un seul champ, ou les trois listes de DateSelect (jour, mois, année). '' si rien n'est choisi. */
export function readDay(form: FormData, name: string): string {
  const one = form.get(name);
  if (typeof one === 'string') return one.trim();
  const [d, m, y] = ['j', 'm', 'a'].map((k) => String(form.get(`${name}-${k}`) ?? '').trim());
  return d || m ? `${y}-${m.padStart(2, '0')}-${d.padStart(2, '0')}` : '';
}

/** Case à cocher : champ caché « off » avant la case, la dernière valeur gagne. Absente : undefined. */
export const checked = (form: FormData, name: string) => (form.has(name) ? ['on', 'true', '1'].includes(String(form.getAll(name).at(-1))) : undefined);
