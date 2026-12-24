import { describe, expect, it } from 'vitest';
import { cleanUrl, pageOf } from '../../src/scripts/analytics';

describe('mesure : rien de personnel dans l’adresse', () => {
  it.each([
    ['https://wheres.coffee/fr/explore/?q=rue+de+chez+moi&tag=matcha#x', 'https://wheres.coffee/fr/explore/'],
    ['https://wheres.coffee/fr/connexion/?next=%2Ffr%2Fprofil%2F&email=a%40example.test', 'https://wheres.coffee/fr/connexion/'],
    ['https://wheres.coffee/fr/desabonnement/?token=abc', 'https://wheres.coffee/fr/desabonnement/'],
    ['https://wheres.coffee/fr/membres/un-pseudo/', 'https://wheres.coffee/fr/membres/profil/'],
    ['https://wheres.coffee/fr/?utm_source=instagram&utm_campaign=noel&q=x', 'https://wheres.coffee/fr/?utm_source=instagram&utm_campaign=noel'],
  ])('%s', (from, to) => expect(cleanUrl(from)).toBe(to));
});

it('type de page d’après le chemin', () => {
  expect(pageOf('/fr/')).toEqual({ page_type: 'accueil' });
  expect(pageOf('/fr/profil/amis/')).toEqual({ page_type: 'profil' });
  expect(pageOf('/fr/belgique/liege/')).toEqual({ page_type: 'ville', city: 'liege' });
  expect(pageOf('/fr/belgique/liege/mapa/')).toEqual({ page_type: 'cafe', city: 'liege', cafe: 'mapa' });
  expect(pageOf('/fr/belgique/liege/quartier/centre/')).toEqual({ page_type: 'quartier', city: 'liege' });
  expect(pageOf('/fr/belgique/liege/cafes/matcha/')).toEqual({ page_type: 'theme', city: 'liege' });
});
