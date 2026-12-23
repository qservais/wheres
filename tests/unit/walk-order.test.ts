import { describe, expect, it } from 'vitest';
import { walkOrder } from '../../src/lib/geo';

const p = (id: string, lon: number, lat = 50.64) => ({ id, lat, lon });
describe('ordre de marche', () => {
  it('suit la rue d’un bout à l’autre, quel que soit l’ordre reçu', () => {
    const ids = walkOrder([p('c', 5.573), p('a', 5.571), p('d', 5.574), p('b', 5.572)]).map((x) => x.point.id).join('');
    expect(['abcd', 'dcba']).toContain(ids);
  });
  it('chaque adresse une seule fois, départ à zéro, liste vide acceptée', () => {
    const walk = walkOrder([p('a', 5.57), p('b', 5.57), p('c', 5.58, 50.65)]);
    expect(new Set(walk.map((x) => x.point.id)).size).toBe(3);
    expect(walk[0].m).toBe(0);
    expect(walkOrder([])).toEqual([]);
  });
});
