/** Langues dont les textes d'interface existent : le choix proposé aux membres et les traductions suivent la même liste. */
export const LANGS = ['fr', 'nl', 'en', 'es'] as const;
export type Lang = (typeof LANGS)[number];
/** Seules les langues traduites sont publiées (pas de hreflang vers des pages inexistantes). */
export const PUBLISHED_LANGS: readonly Lang[] = ['fr'];
export const isPublishedLang = (l: string | undefined): l is Lang => PUBLISHED_LANGS.includes(l as Lang);

// Textes des composants V7 (kit, src/i18n/*.json, 64 clés). fr/nl/en/es préparés ; seule la publication décide des pages exposées.
import fr from '../i18n/fr.json';
import nl from '../i18n/nl.json';
import en from '../i18n/en.json';
import es from '../i18n/es.json';

export const UI_LANGS = LANGS;
export type UiLang = Lang;
export type MessageKey = keyof typeof fr;
export const MESSAGES: Record<UiLang, Record<MessageKey, string>> = { fr, nl, en, es };

/** Langue d'interface : nl/en/es telles quelles, tout le reste (fr, de, inconnue) en français. */
export const uiLang = (lang: string | undefined): UiLang => (UI_LANGS.includes(lang as UiLang) ? (lang as UiLang) : 'fr');

/**
 * Texte traduit. Gère `{var}` et le pluriel ICU `{n, plural, one {…} other {…} =0 {…}}` (« # » = nombre formaté),
 * via Intl.PluralRules ; repli sur le français si la clé manque dans la langue.
 */
export function t(lang: string | undefined, key: MessageKey, vars: Record<string, string | number> = {}): string {
  const l = uiLang(lang);
  return format(MESSAGES[l][key] ?? MESSAGES.fr[key] ?? key, l, vars);
}

function format(msg: string, lang: UiLang, vars: Record<string, string | number>): string {
  let out = '';
  for (let i = 0; i < msg.length; ) {
    if (msg[i] !== '{') { out += msg[i++]; continue; }
    const end = matching(msg, i);
    const [name, type, ...rest] = msg.slice(i + 1, end).split(',');
    const v = vars[name.trim()];
    if (type?.trim() === 'plural') {
      const n = Number(v);
      const branches = new Map<string, string>();
      const body = rest.join(',');
      for (let j = 0; j < body.length; ) {
        const open = body.indexOf('{', j);
        if (open < 0) break;
        const close = matching(body, open);
        branches.set(body.slice(j, open).trim(), body.slice(open + 1, close));
        j = close + 1;
      }
      const branch = branches.get(`=${n}`) ?? branches.get(new Intl.PluralRules(lang).select(n)) ?? branches.get('other') ?? '';
      out += format(branch, lang, vars).replaceAll('#', new Intl.NumberFormat(lang).format(n));
    } else out += v ?? '';
    i = end + 1;
  }
  return out;
}

const matching = (s: string, open: number) => {
  for (let d = 0, i = open; i < s.length; i++) {
    if (s[i] === '{') d++;
    else if (s[i] === '}' && --d === 0) return i;
  }
  throw new SyntaxError(`Message ICU mal formé : ${s}`);
};
