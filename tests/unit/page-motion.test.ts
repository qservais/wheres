import { describe, expect, it } from 'vitest';
import { MOTIONS, durationOf, frameFor } from '../../src/scripts/page-motion';

// Comme tests/check.cjs du kit motion : séquences dans les bornes, image à 0 / step / fin, largeur du viewBox = 256 × images.
// Lu à la transformation par Vite (le test tourne dans workerd, sans node:fs).
const sprites = import.meta.glob('/public/brand/motion/*.svg', { query: '?raw', import: 'default', eager: true }) as Record<string, string>;

describe('frise des mascottes animées', () => {
  for (const [name, m] of Object.entries(MOTIONS)) {
    it(name, () => {
      expect(m.sequence.every((n) => Number.isInteger(n) && n >= 0 && n < m.frames)).toBe(true);
      expect(frameFor(m, 0)).toBe(m.sequence[0]);
      expect(frameFor(m, m.step)).toBe(m.sequence[1]);
      expect(frameFor(m, durationOf(m) - 1)).toBe(m.sequence.at(-1));
      expect(frameFor(m, 99_999)).toBe(m.sequence.at(-1));
      const svg = sprites[`/public/brand/motion/${m.file}`];
      expect(svg, m.file).toBeTypeOf('string');
      expect(svg).toContain(`viewBox="0 0 ${256 * m.frames} 256"`);
      // Sûr dans <img>/background-image, y compris Safari iOS (les <pattern> y sortent en noir).
      expect(svg).not.toMatch(/<script|<pattern|<foreignObject|<image|\son[a-z]+\s*=|href\s*=\s*["']?(https?:|data:|\/\/)/i);
    });
  }
});
