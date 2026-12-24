import { describe, expect, it } from 'vitest';
import { notReleased, wholeNumber } from '../../src/domain/ops/limits';

describe('limites de la gestion', () => {
  it('historique : un entier de 1 à 90, rien d’autre', () => {
    expect([1, '1', '20', 90].map((v) => wholeNumber(v, 90, 'limite'))).toEqual([1, 1, 20, 90]);
    for (const v of ['0', '-1', '91', '5.5', '1e1', '', ' 5', 'abc', '9999999999', NaN, Infinity]) expect(() => wholeNumber(v, 90, 'limite'), String(v)).toThrow(/1 à 90/);
  });
  it('production : seulement un dossier identique à main', () => {
    const same = { behind: 0, ahead: 0, modified: [] };
    expect(notReleased(same)).toBeNull();
    expect(notReleased({ ...same, modified: ['src/a.ts'] })).toMatch(/non enregistrées \(src\/a\.ts\)/);
    expect(notReleased({ ...same, ahead: 1 })).toMatch(/pas été fusionné/);
    expect(notReleased({ ...same, behind: 2 })).toMatch(/retard/);
  });
});
