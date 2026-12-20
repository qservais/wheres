import { describe, expect, it } from 'vitest';
import { ENVIES } from '../../src/domain/cafes';
import { bandStyle, rubriqueColor, rubriqueLayout } from '../../src/lib/rubriques';

describe('mise en page des rubriques (slugs de ENVIES)', () => {
  it('associe chaque envie à son format', () => {
    expect(rubriqueLayout('specialite')).toBe('cards');
    expect(rubriqueLayout('travailler')).toBe('list');
    expect(rubriqueLayout('brunch')).toBe('carousel');
    expect(rubriqueLayout('torrefie-sur-place')).toBe('stickers');
    expect(rubriqueLayout('terrasse')).toBe('cards');
    expect(rubriqueLayout('inconnue')).toBe('cards');
  });
  it('ne vise que des envies qui existent', () => {
    const slugs = ENVIES.map((e) => e.slug);
    for (const s of ['specialite', 'travailler', 'brunch', 'torrefie-sur-place']) expect(slugs).toContain(s);
  });
  it('alterne Tomate, Miel, Praline et cobalt, sans vert', () => {
    expect([0, 1, 2, 3, 4].map(rubriqueColor)).toEqual(['tomate', 'miel', 'praline', 'cobalt', 'tomate']);
  });
});

describe('encre du bandeau', () => {
  it('garde un texte lisible (AA) sur chaque aplat', () => {
    expect(bandStyle('tomate')).toBe('--band: var(--tomate); --band-ink: var(--espresso)');
    expect(bandStyle('cobalt')).toContain('--band-ink: var(--paper)');
  });
});
