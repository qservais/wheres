import { describe, expect, it } from 'vitest';

// Le vert Cardamome (#1E4A37) a quitté la palette : crème, cobalt, Tomate, Miel, Praline.
// Lu à la transformation par Vite (le test tourne dans workerd, sans node:fs).
const files = {
  ...import.meta.glob('/src/**/*.{astro,css,ts}', { query: '?raw', import: 'default', eager: true }),
  ...import.meta.glob('/public/brand/**/*.svg', { query: '?raw', import: 'default', eager: true }),
} as Record<string, string>;

// shortcut: à retirer après les tâches 1, 2, 4 et 5 (fichiers tenus par ces agents, encore en cours).
const EXCLUDED = [
  '/src/components/TabBar.astro',
  '/public/brand/icons/sprite.svg',
  '/src/pages/[lang]/passport.astro',
  '/src/components/PassportPage.astro',
  '/src/components/PassportStats.astro',
  '/src/components/PassportBook.astro',
  '/src/components/CafeMap.astro',
  '/src/pages/[lang]/[pays]/[ville]/index.astro',
];
const excluded = (p: string) => EXCLUDED.includes(p) || p.startsWith('/src/components/rubriques/');

// Le nom, le hex, et les usages de l'ancien alias (--forest reste défini, sans vert, pour les fichiers exclus).
const GREEN = /cardamome|#1e4a37|var\(--forest\)|class="[^"]*\bbtn-forest/i;

describe('palette sans vert', () => {
  it('lit bien les sources', () => {
    expect(Object.keys(files).length).toBeGreaterThan(50);
  });
  it('aucun fichier ne contient le vert', () => {
    const hits = Object.entries(files)
      .filter(([p, src]) => !excluded(p) && GREEN.test(src))
      .map(([p]) => p);
    expect(hits).toEqual([]);
  });
});
