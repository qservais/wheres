import { describe, expect, it } from 'vitest';
import { buildQueue, type RevealMeta } from '../../src/scripts/sticker-reveal';

const meta: RevealMeta = {
  'premier-tampon': { name: 'Premier tampon', img: '/brand/stickers/36-premier-tampon.svg', delta: 50 },
  'new-city': { name: 'Nouvelle ville', img: '/brand/stickers/27-new-city.svg', delta: 50 },
  quartier: { name: 'Quartier', img: '#rv-quartier', delta: 50 },
  'shop:moka': { name: 'Moka', img: '/brand/stickers/16-moka.svg', delta: -90 },
};

describe('file de révélation', () => {
  it('garde l’ordre de newBadges', () => {
    expect(buildQueue(['new-city', 'premier-tampon'], meta).map((i) => i.id)).toEqual(['new-city', 'premier-tampon']);
  });
  it('ignore les identifiants inconnus', () => {
    expect(buildQueue(['inconnu', 'premier-tampon', 'bronze:nulle-part'], meta).map((i) => i.id)).toEqual(['premier-tampon']);
  });
  it('un badge sans visuel prend le rendu de repli de son genre', () => {
    expect(buildQueue(['quartier:liege:guillemins'], meta)).toEqual([{ id: 'quartier:liege:guillemins', name: 'Quartier', img: '#rv-quartier', delta: 50 }]);
  });
  it('achat en boutique : delta négatif', () => {
    expect(buildQueue(['shop:moka'], meta)[0].delta).toBe(-90);
  });
});
