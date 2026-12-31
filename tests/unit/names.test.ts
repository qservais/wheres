import { describe, expect, it } from 'vitest';
import { formatPhone, frTypo, served } from '../../src/domain/cafes';
import { branchInAddress, lignesNom, splitCafeName } from '../../src/lib/names';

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

describe('branchInAddress', () => {
  it("l'antenne qui n'est que la rue : casse, accents, espaces, numéro et boîte", () => {
    for (const [b, a] of [['rue des Guillemins', 'Rue des Guillemins 106'], ['Rue de la  Cathédrale', 'rue de la cathedrale 32 bte 2'], ['rue Hors-Château', 'Rue Hors Château, 5'], ['Guillemins', 'Place des Guillemins 2']])
      expect(branchInAddress(b, a), `${b} / ${a}`).toBe(true);
  });
  it('un vrai nom distinct reste', () => {
    for (const [b, a] of [['Gare', 'Rue des Guillemins 106'], ['rue des Mineurs', 'Rue des Mineur 21'], ['Carré', 'Rue du Pot d’Or 12']])
      expect(branchInAddress(b, a), `${b} / ${a}`).toBe(false);
  });
});

describe('étiquette de la une', () => {
  it('un nom long se coupe au plus égal, un nom court reste entier', () => {
    expect(lignesNom('Grain')).toEqual(['Grain']);
    expect(lignesNom('Baliô Café')).toEqual(['Baliô Café']);
    expect(lignesNom('Les cafés Meers')).toEqual(['Les cafés', 'Meers']);
    expect(lignesNom('De Verzonnen Kop')).toEqual(['De Verzonnen', 'Kop']);
    expect(lignesNom('Hors-Château-Coffee')).toEqual(['Hors-Château-Coffee']);
  });
});

describe('textes de la fiche', () => {
  it('« On y trouve » : ce qui se boit ou se mange, en français, sans doublon', () => {
    expect(served(['specialty coffee', 'coffee shop', 'breakfast', 'petit-déjeuner', 'terrasse', 'Wi-Fi', 'matcha'])).toEqual(['café de spécialité', 'petit-déjeuner', 'matcha']);
  });
  it('téléphone belge espacé à l’affichage, autre forme inchangée', () => {
    expect(formatPhone('+32496714498')).toBe('+32 496 71 44 98');
    expect(formatPhone('+32 4 223 02 32')).toBe('+32 4 223 02 32');
    expect(formatPhone('+3242230232')).toBe('+32 4 223 02 32');
    expect(formatPhone('+33 1 42 00 00 00')).toBe('+33 1 42 00 00 00');
  });
  it('apostrophe typographique pour l’élision, pas pour un nom anglais', () => {
    expect(frTypo("l'assiette, aujourd'hui, jusqu'à Sam's et Where's Coffee")).toBe('l’assiette, aujourd’hui, jusqu’à Sam\'s et Where\'s Coffee');
  });
});
