import { describe, expect, it } from 'vitest';
import { homePicks } from '../../src/domain/cafes';

const cafe = (id: string, photo: string | null = null) => ({ id, photo });

describe('homePicks', () => {
  it('met les fiches avec photo devant, sans changer l’ordre reçu', () => {
    const ids = homePicks([cafe('a'), cafe('b', 'b.webp'), cafe('c'), cafe('d', 'd.webp')]).map((c) => c.id);
    expect(ids).toEqual(['b', 'd', 'a', 'c']);
  });

  it('garde un nombre pair, huit au plus', () => {
    expect(homePicks([cafe('a'), cafe('b'), cafe('c')])).toHaveLength(2);
    expect(homePicks(Array.from({ length: 11 }, (_, i) => cafe(`c${i}`)))).toHaveLength(8);
  });

  it('ne rend rien pour un seul café ou aucun : pas de titre orphelin', () => {
    expect(homePicks([])).toEqual([]);
    expect(homePicks([cafe('a', 'a.webp')])).toEqual([]);
  });
});
