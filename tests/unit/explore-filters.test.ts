import { describe, expect, it } from 'vitest';
import { attrLabel, envieOf, envieUrl, readFilters, suggestEnvies, toggledUrl } from '../../src/lib/explore-filters';

const u = (s: string) => new URL(s, 'https://wheres.coffee');

describe('filtres Explorer', () => {
  it('lit l’état de l’URL', () => {
    expect(readFilters(u('/fr/explore/?q=bali&tag=matcha&tag=matcha&nonvisites=1').searchParams)).toEqual({ q: 'bali', tags: ['matcha'], unvisited: true });
  });

  it('bascule un filtre sans JS, en gardant le reste', () => {
    expect(toggledUrl(u('/fr/explore/?q=rue&tag=brunch&toggle=tag:matcha'))).toBe('/fr/explore/?q=rue&tag=brunch&tag=matcha');
    expect(toggledUrl(u('/fr/explore/?tag=brunch&tag=matcha&toggle=tag:brunch'))).toBe('/fr/explore/?tag=matcha');
    expect(toggledUrl(u('/fr/explore/?toggle=nonvisites'))).toBe('/fr/explore/?nonvisites=1');
    expect(toggledUrl(u('/fr/explore/?nonvisites=1&toggle=nonvisites'))).toBe('/fr/explore/');
    expect(toggledUrl(u('/fr/explore/?q=x&tag=a&toggle=tout'))).toBe('/fr/explore/');
    expect(toggledUrl(u('/fr/explore/?q=&tag=a&toggle=tag:b'))).toBe('/fr/explore/?tag=a&tag=b');
    expect(toggledUrl(u('/fr/explore/?tag=a'))).toBeNull();
  });

  it('libellé court, même donnée', () => {
    expect(attrLabel('chiens')).toBe('Chiens admis');
    expect(attrLabel('matcha')).toBe('Matcha');
  });

  const dispo = new Set(['matcha', 'brunch', 'filtre', 'chiens', 'maintenant']);
  it('un mot qui nomme un filtre est ce filtre : accents, casse, espaces, libellés long et court', () => {
    expect(envieOf('matcha', dispo)).toBe('matcha');
    expect(envieOf('  BRUNCH ', dispo)).toBe('brunch');
    expect(envieOf('Café   filtre', dispo)).toBe('filtre');
    expect(envieOf('cafe filtre', dispo)).toBe('filtre');
    expect(envieOf('chiens admis', dispo)).toBe('chiens');
    expect(envieOf('Chiens bienvenus', dispo)).toBe('chiens');
  });
  it('un nom proche d’un filtre, un filtre sans café ou un mot vide restent une recherche de texte', () => {
    expect(envieOf('matcha bar', dispo)).toBeNull();
    expect(envieOf('brunchs', dispo)).toBeNull();
    expect(envieOf('terrasse', dispo)).toBeNull(); // aucun café avec terrasse ici
    expect(envieOf('maintenant', dispo)).toBeNull(); // pas une envie
    expect(envieOf('', dispo)).toBeNull();
  });
  it('lien direct : le mot devient le filtre, sans mot résiduel, le reste est gardé', () => {
    expect(envieUrl(u('/fr/explore/?q=Matcha'), dispo)).toBe('/fr/explore/?tag=matcha');
    expect(envieUrl(u('/fr/carte/?q=brunch&tag=maintenant&nonvisites=1&tri=likes'), dispo)).toBe('/fr/carte/?tag=maintenant&nonvisites=1&tri=likes&tag=brunch');
    expect(envieUrl(u('/fr/explore/?q=matcha&tag=matcha'), dispo)).toBe('/fr/explore/?tag=matcha');
    expect(envieUrl(u('/fr/explore/?q=rue+matcha'), dispo)).toBeNull();
    expect(envieUrl(u('/fr/explore/?tag=matcha'), dispo)).toBeNull();
  });
  it('suggestions : seuls les filtres qui ont des cafés, avec leur nombre', () => {
    expect(suggestEnvies([{ tags: ['matcha', 'chiens'] }, { tags: ['matcha'] }, { tags: [] }])).toEqual([
      { n: 'Matcha', k: ['matcha'], c: 2 }, { n: 'Chiens admis', k: ['chiens', 'chiens bienvenus', 'chiens admis'], c: 1 },
    ]);
  });
});
