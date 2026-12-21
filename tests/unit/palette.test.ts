import { describe, expect, it } from 'vitest';

// Le vert Cardamome (#1E4A37) a quitté la palette : crème, cobalt, Tomate, Miel, Praline.
// Lu à la transformation par Vite (le test tourne dans workerd, sans node:fs).
const files = {
  ...import.meta.glob('/src/**/*.{astro,css,ts}', { query: '?raw', import: 'default', eager: true }),
  ...import.meta.glob('/public/brand/**/*.svg', { query: '?raw', import: 'default', eager: true }),
} as Record<string, string>;

// Le nom, le hex, et l'ancien alias --forest / .btn-forest (supprimés).
const GREEN = /cardamome|#1e4a37|--forest\b|\bbtn-forest\b/i;

/** Teinte d'un hex en degrés et saturation (0-1), pour repérer n'importe quel vert. */
function hsl(hex: string) {
  const h = hex.length === 4 ? [...hex.slice(1)].map((c) => c + c).join('') : hex.slice(1);
  const [r, g, b] = [0, 2, 4].map((i) => parseInt(h.slice(i, i + 2), 16) / 255);
  const max = Math.max(r, g, b), min = Math.min(r, g, b), d = max - min;
  const l = (max + min) / 2;
  const s = d === 0 ? 0 : d / (1 - Math.abs(2 * l - 1));
  const hue = d === 0 ? 0 : max === r ? 60 * (((g - b) / d) % 6) : max === g ? 60 * ((b - r) / d + 2) : 60 * ((r - g) / d + 4);
  return { hue: (hue + 360) % 360, s };
}
const isGreen = (hex: string) => { const { hue, s } = hsl(hex); return hue >= 75 && hue <= 170 && s > 0.2; };

// Exception légitime : le « G » officiel de Google (#34A853) sur le bouton « Continuer avec Google »,
// imposé par les règles de marque de Google ; ce n'est pas une couleur de la DA.
const GOOGLE_LOGO = { file: '/src/pages/[lang]/connexion.astro', hex: '#34A853' };

// Exception décidée par Quentin : le vert Cardamome reste l'encre de certains cachets du journal, et nulle part ailleurs.
const STAMP_INK = '#1E4A37';
// Décision de Quentin du 2026-12-21 : les objets collectionnés (stickers publics FR et internationaux, stickers secrets)
// reprennent leurs SVG du kit V7 octet pour octet, vert Cardamome compris. Le vert reste interdit dans l'UI, le CSS et les composants.
const collectible = (p: string) => p.startsWith('/public/brand/stickers/') || p.startsWith('/src/secret/scc/') && p.endsWith('.svg');
const stampInkAllowed = (p: string) => p === '/src/lib/visit-stamps.ts' || p.startsWith('/public/brand/stamps/') || p.startsWith('/public/brand/visit-stamps/');

describe('palette sans vert', () => {
  it('lit bien les sources', () => {
    expect(Object.keys(files).length).toBeGreaterThan(50);
  });
  it('aucun fichier ne contient le vert Cardamome ni son ancien alias', () => {
    const hits = Object.entries(files)
      .filter(([p]) => !collectible(p))
      .filter(([p, src]) => GREEN.test(stampInkAllowed(p) ? src.replaceAll(new RegExp(STAMP_INK, 'gi'), '') : src))
      .map(([p]) => p);
    expect(hits).toEqual([]);
  });
  it('aucune couleur verte, hors le logo Google de la connexion', () => {
    const hits = Object.entries(files).filter(([p]) => !collectible(p)).flatMap(([p, src]) =>
      (src.match(/#[0-9a-f]{6}\b|#[0-9a-f]{3}\b/gi) ?? [])
        .filter((hex) => isGreen(hex) && !(p === GOOGLE_LOGO.file && hex.toUpperCase() === GOOGLE_LOGO.hex)
          && !(stampInkAllowed(p) && hex.toUpperCase() === STAMP_INK))
        .map((hex) => `${p} ${hex}`));
    expect(hits).toEqual([]);
  });
  it('les stickers collectionnés gardent leur vert (décision du 2026-12-21)', () => {
    expect(files['/public/brand/stickers/18-matcha-club.svg']).toMatch(/#1e4a37/i);
  });
  it('le logo Google est bien là où l’exception le dit', () => {
    expect(files[GOOGLE_LOGO.file]).toMatch(new RegExp(GOOGLE_LOGO.hex, 'i'));
  });
});
