// Format de chaque rubrique de la page ville, par slug d'envie (ENVIES dans domain/cafes).
// Pas d'envie « coups de cœur » : la spécialité tient ce rôle (grandes cartes photo).
export type RubriqueLayout = 'cards' | 'list' | 'carousel' | 'stickers';

const LAYOUTS: Record<string, RubriqueLayout> = {
  specialite: 'cards',
  travailler: 'list',
  brunch: 'carousel',
  'torrefie-sur-place': 'stickers',
};

export const rubriqueLayout = (envie: string): RubriqueLayout => LAYOUTS[envie] ?? 'cards';

/** Bandeau de la n-ième rubrique : Tomate, Miel, Praline, cobalt, puis on recommence. */
const COLORS = ['tomate', 'miel', 'praline', 'cobalt'] as const;
export type RubriqueColor = (typeof COLORS)[number];
export const rubriqueColor = (i: number): RubriqueColor => COLORS[i % COLORS.length];
/** Variables CSS du bandeau : l'aplat et l'encre lisible dessus (AA en petit texte : Espresso sur Tomate, Crema sur cobalt, Espresso sur Praline, cobalt sur Miel). */
const BAND_INK: Record<RubriqueColor, string> = { tomate: 'espresso', miel: 'ink', praline: 'espresso', cobalt: 'paper' };
export const bandStyle = (c: RubriqueColor) => `--band: var(--${c}); --band-ink: var(--${BAND_INK[c]})`;
