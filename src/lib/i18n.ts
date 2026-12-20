export const LANGS = ['fr', 'en', 'nl', 'de'] as const;
export type Lang = (typeof LANGS)[number];
/** Seules les langues traduites sont publiées (pas de hreflang vers des pages inexistantes). */
export const PUBLISHED_LANGS: readonly Lang[] = ['fr'];
export const isPublishedLang = (l: string | undefined): l is Lang => PUBLISHED_LANGS.includes(l as Lang);
