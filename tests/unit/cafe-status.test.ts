import { describe, expect, it } from 'vitest';
import { cafeStatuses, isVisited } from '../../src/lib/cafe-status';

describe('cafeStatuses', () => {
  it('confirmée > déclarée > à visiter, selon la donnée', () => {
    const m = cafeStatuses(
      [{ cafeId: 'a', confirmation: 'confirmed' }, { cafeId: 'a', confirmation: 'declared' }, { cafeId: 'b', confirmation: 'declared' }],
      ['a', 'b', 'c'],
    );
    expect(m.get('a')).toBe('confirmed');
    expect(m.get('b')).toBe('declared');
    expect(m.get('c')).toBe('saved');
    expect(m.get('d')).toBeUndefined();
    expect([...m.values()].filter(isVisited)).toHaveLength(2);
  });
});
