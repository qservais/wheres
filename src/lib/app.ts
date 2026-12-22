// App mobile (coque Capacitor, mobile/) : elle se signale par un suffixe d'User-Agent « WheresCoffeeApp/<version> (ios|android) ».
// Règle de parité (docs/superpowers/specs/2026-12-22-app-mobile-design.md) : à ne lire côté serveur que sur des pages `private, no-store`.
export const APP_UA = /WheresCoffeeApp\/[\d.]+ \((ios|android)\)/;
export type AppPlatform = 'ios' | 'android';
export const appPlatform = (ua: string | null | undefined): AppPlatform | null => (ua?.match(APP_UA)?.[1] as AppPlatform | undefined) ?? null;
