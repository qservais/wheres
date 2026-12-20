import { describe, expect, it } from 'vitest';
import { splitCafeName } from '../../src/lib/names';

describe('splitCafeName', () => {
  it("sépare l'antenne entre parenthèses finale", () => {
    expect(splitCafeName('Baliô Café (rue Hors-Château)')).toEqual({ main: 'Baliô Café', branch: 'rue Hors-Château' });
  });
  it('laisse un nom simple intact', () => {
    expect(splitCafeName('Café Wuasikamas')).toEqual({ main: 'Café Wuasikamas', branch: null });
  });
  it("ignore une parenthèse qui n'est pas en fin de nom", () => {
    expect(splitCafeName('Le (petit) Café')).toEqual({ main: 'Le (petit) Café', branch: null });
  });
});
