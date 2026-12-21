import { describe, expect, it } from 'vitest';
import { attrLabel, readFilters, toggledUrl } from '../../src/lib/explore-filters';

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
});
