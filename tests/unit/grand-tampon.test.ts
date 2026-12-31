import { expect, it } from 'vitest';
import { DUREE, lignes } from '../../src/scripts/grand-tampon';

it('le nom du café prend la coupe qui le laisse le plus gros, sur une ligne s’il la remplit, trois lignes au plus, sans perdre un mot', () => {
  expect(lignes('DARIUS')).toEqual(['DARIUS']);
  expect(lignes('BALIÔ CAFÉ')).toEqual(['BALIÔ CAFÉ']); // sur deux lignes, la moitié du cadre restait vide
  expect(lignes('8GRAMS STORE')).toEqual(['8GRAMS', 'STORE']);
  expect(lignes('COMPTOIR DES ARTISANS TORRÉFACTEURS')).toEqual(['COMPTOIR', 'DES ARTISANS', 'TORRÉFACTEURS']);
  for (const nom of ['LE PETIT CAFÉ DU COIN DE LA RUE', "L'ATELIER"]) { expect(lignes(nom).join(' ')).toBe(nom); expect(lignes(nom).length).toBeLessThanOrEqual(3); }
});

it("ne retarde pas les stickers ni le ticket plus que l'ancien moment (2,4 s)", () => expect(DUREE).toBeLessThanOrEqual(2400));
