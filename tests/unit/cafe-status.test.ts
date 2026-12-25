import { describe, expect, it } from 'vitest';
import { cafeStatuses, isVisited, lastVisitLine, leftHint } from '../../src/lib/cafe-status';
import { goalText } from '../../src/domain/passport';

describe('cafeStatuses', () => {
  it('sur place > déclarée > souvenir > à visiter, selon la donnée', () => {
    const m = cafeStatuses(
      [
        { cafeId: 'a', confirmation: 'confirmed' }, { cafeId: 'a', confirmation: 'declared' },
        { cafeId: 'b', confirmation: 'declared', retro: 'month' }, { cafeId: 'b', confirmation: 'declared', retro: null },
        { cafeId: 'e', confirmation: 'declared', retro: 'unknown' },
      ],
      ['a', 'b', 'c', 'e'],
    );
    expect(m.get('a')).toBe('confirmed');
    expect(m.get('b')).toBe('declared');
    expect(m.get('e')).toBe('souvenir'); // un souvenir n'est jamais une visite confirmée
    expect(m.get('c')).toBe('saved');
    expect(m.get('d')).toBeUndefined();
    expect([...m.values()].filter(isVisited)).toHaveLength(3);
  });
});

describe('fiche café : dernier passage et progression (issue 114)', () => {
  const today = '2026-12-25';
  it('la visite la plus récente, pas la dernière saisie ; l’année seulement si elle diffère', () => {
    // Saisie dans cet ordre : la visite ancienne est entrée après la récente.
    expect(lastVisitLine([{ on: '2026-03-12', retro: null }, { on: '2025-11-02', retro: 'day' }], today)).toBe('Dernier passage le 12 mars');
    expect(lastVisitLine([{ on: '2025-11-01', retro: 'day' }], today)).toBe('Dernier passage le 1er novembre 2025');
    expect(lastVisitLine([{ on: '2026-08-01', retro: 'month' }], today)).toBe('Dernier passage en août');
    expect(lastVisitLine([{ on: '2025-08-01', retro: 'month' }], today)).toBe('Dernier passage en août 2025');
  });
  it('souvenirs sans date : « daté » s’ils se mêlent à des dates, rien du tout s’ils sont seuls ou sans passage', () => {
    expect(lastVisitLine([{ on: '2026-03-12', retro: null }, { on: '2026-12-20', retro: 'unknown' }], today)).toBe('Dernier passage daté le 12 mars');
    expect(lastVisitLine([{ on: '2026-12-20', retro: 'unknown' }], today)).toBeNull();
    expect(lastVisitLine([], today)).toBeNull();
  });
  it('sous la barre : pluriel, singulier, ville complète, jamais « Encore 0 »', () => {
    expect([7, 1, 0].map(leftHint)).toEqual(['Encore 7 cafés à découvrir', 'Plus qu’un café à découvrir', 'Ville complète']);
  });
  it('prochain palier de ville en cafés ; les autres objectifs gardent leur phrase', () => {
    const ville = { name: 'Argent', description: '', family: 'ville' as const, city: 'Liège', citySlug: 'liege' };
    expect(goalText('argent:liege', ville, 2)).toBe('Plus que 2 cafés à Liège pour décrocher le sticker Argent\u00a0!');
    expect(goalText('argent:liege', ville, 1)).toBe('Plus qu’un café à Liège pour décrocher le sticker Argent\u00a0!');
    // Même famille « ville », autre unité : tampons sur place, quartiers. Jamais « cafés ».
    expect(goalText('local-legend:liege', { ...ville, name: 'Local Legend' }, 5)).toBe('Encore 5 pour Liège · Local Legend.');
    expect(goalText('carnet-complet:liege', { ...ville, name: 'Carnet complet' }, 1)).toBe('Plus qu’un pas pour Liège · Carnet complet.');
    const quartier = { name: 'Outremeuse', description: '', family: 'quartier' as const, city: 'Liège', citySlug: 'liege' };
    expect(goalText('quartier:liege:outremeuse', quartier, 3)).toBe('Encore 3 pour Outremeuse.');
    expect(goalText('quartier:liege:outremeuse', quartier, 1)).toBe('Plus qu’un pas pour Outremeuse.');
  });
});
