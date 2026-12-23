import { describe, expect, it } from 'vitest';

// Une passe typographique a déjà glissé une espace fine dans « .sources :global(h2) » : pour le navigateur, c'est une lettre du nom de classe.
const files = import.meta.glob(['../../src/**/*.astro', '../../src/**/*.css'], { query: '?raw', import: 'default', eager: true }) as Record<string, string>;

describe('CSS', () => {
  it('aucune espace insécable hors des commentaires et des textes générés', () => {
    const bad = Object.entries(files).flatMap(([file, src]) => (file.endsWith('.css') ? [src] : [...src.matchAll(/<style[^>]*>([\s\S]*?)<\/style>/g)].map((m) => m[1]))
      .flatMap((css) => css.replace(/\/\*[\s\S]*?\*\//g, '').replace(/'[^'\n]*'|"[^"\n]*"/g, '').split('\n')).filter((l) => /[\u00a0\u202f]/.test(l)).map((l) => `${file} : ${l.trim()}`));
    expect(Object.keys(files).length).toBeGreaterThan(50);
    expect(bad).toEqual([]);
  });
});
