import { describe, expect, it } from 'vitest';
import { groupByBrand, visitedCount, type CafeGroup } from '../../src/domain/cafe-groups';
import { addrMatches, countLabel, type FilterState } from '../../src/scripts/cafe-filter';

const g = (id: string, cityId = 'lg'): CafeGroup => ({ id, slug: id, name: id, cityId });
const cafe = (id: string, citySlug = 'liege') => ({ id, citySlug });
const st = (p: Partial<FilterState>): FilterState => ({ q: '', tags: [], unvisited: false, ...p });

describe('groupByBrand : affichage seulement', () => {
  it('deux adresses d’une enseigne = une entrée, les autres restent seules, ordre conservé', () => {
    const groups = new Map([['a1', g('balio')], ['a2', g('balio')]]);
    const out = groupByBrand([cafe('a1'), cafe('x'), cafe('a2')], groups);
    expect(out.map((b) => b.members.map((m) => m.id))).toEqual([['a1', 'a2'], ['x']]);
    expect(out[0].group?.id).toBe('balio');
  });

  it('jamais entre deux villes, même si la donnée dit le même groupe', () => {
    const groups = new Map([['a1', g('mug')], ['b1', g('mug')]]);
    expect(groupByBrand([cafe('a1', 'liege'), cafe('b1', 'namur')], groups)).toHaveLength(2);
  });

  it('visites comptées adresse par adresse', () => {
    expect(visitedCount([cafe('a1'), cafe('a2')], new Set(['a2', 'zz']))).toBe(1);
  });
});

describe('filtres évalués par adresse', () => {
  const matcha = { tags: ['matcha'], text: 'meers cockerill', visited: false };
  const brunch = { tags: ['brunch'], text: 'meers adalbert', visited: true };
  it('pas de AND entre deux adresses : matcha + brunch ne matche aucune des deux', () => {
    expect([matcha, brunch].some((a) => addrMatches(a, st({ tags: ['matcha', 'brunch'] })))).toBe(false);
  });
  it('seule l’adresse qui a le tag est retenue', () => {
    expect([matcha, brunch].filter((a) => addrMatches(a, st({ tags: ['matcha'] })))).toEqual([matcha]);
  });
  it('« non visités » garde l’adresse pas encore visitée', () => {
    expect([matcha, brunch].filter((a) => addrMatches(a, st({ unvisited: true })))).toEqual([matcha]);
  });
  it('compte : cafés (adresses) d’abord, enseignes si différent', () => {
    expect(countLabel(38, 34)).toBe('38 cafés · 34 enseignes');
    expect(countLabel(1, 1)).toBe('1 café');
  });
});
