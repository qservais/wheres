import { describe, expect, it } from 'vitest';

// Ton « pote barista » : tutoiement partout, pages légales comprises.
// Lu à la transformation par Vite (le test tourne dans workerd, sans node:fs).
const files = import.meta.glob('/src/**/*.{astro,ts}', { query: '?raw', import: 'default', eager: true }) as Record<string, string>;

const PRONOUN = /\b(vous|votre|vos|vôtres?)\b/i;
// Verbe à la 2e personne du pluriel (« Touchez », « avez ») ; « chez », « assez », « nez » ne sont pas des verbes.
const VERB = /(?<![\p{L}-])(?!(?:chez|assez|nez|rez)\b)\p{L}+ez(?![\p{L}-])/iu;
// Pseudos réservés : « vous » y est une donnée (règle), pas du texte affiché.
// « Rendez-vous café ? » : nom commun (libellé du sticker coffee-date), pas un vouvoiement.
const ignored = (line: string) => line.includes('RESERVED_HANDLES = new Set(') || line.includes('"Rendez-vous café ?"');

const hits = (re: RegExp) =>
  Object.entries(files)
    .flatMap(([p, src]) => src.split('\n').map((l, i) => [p, i + 1, l] as const))
    .filter(([, , l]) => !ignored(l) && re.test(l))
    .map(([p, n, l]) => `${p}:${n}: ${l.trim().slice(0, 100)}`);

describe('tutoiement', () => {
  it('lit bien les sources', () => {
    expect(Object.keys(files).length).toBeGreaterThan(50);
  });
  it('aucun vous, votre ou vos', () => {
    expect(hits(PRONOUN)).toEqual([]);
  });
  it('aucun verbe conjugué au vouvoiement', () => {
    expect(hits(VERB)).toEqual([]);
  });
});
