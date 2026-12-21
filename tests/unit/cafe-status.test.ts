import { describe, expect, it } from 'vitest';
import { cafeStatuses, isVisited } from '../../src/lib/cafe-status';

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
