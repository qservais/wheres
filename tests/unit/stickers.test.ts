import { describe, expect, it } from 'vitest';
import { BADGE_STICKERS, CITY_COMPLETE_STICKERS, STICKERS, stickerForBadge } from '../../src/lib/stickers';

describe('registre des stickers', () => {
  it('48 ids uniques', () => {
    expect(STICKERS).toHaveLength(48);
    expect(new Set(STICKERS.map((s) => s.id)).size).toBe(48);
  });
  it('les correspondances visent des stickers existants', () => {
    const ids = new Set<string>(STICKERS.map((s) => s.id));
    for (const id of [...Object.values(BADGE_STICKERS), ...Object.values(CITY_COMPLETE_STICKERS)]) expect(ids.has(id)).toBe(true);
  });
  it('les visuels de Liège ne servent pas aux autres villes', () => {
    expect(stickerForBadge('bronze:liege')?.id).toBe('bronze-5');
    expect(stickerForBadge('quartier:liege:hors-chateau-marche')?.id).toBe('hors-chateau');
    expect(stickerForBadge('bronze:maastricht')).toBeUndefined();
    expect(stickerForBadge('quartier:liege:guillemins')).toBeUndefined();
    expect(stickerForBadge('theme:bruxelles:brunch')).toBeUndefined();
    expect(stickerForBadge('carnet-complet:liege')?.id).toBe('carnet-complet');
    expect(stickerForBadge('carnet-complet:bruxelles')).toBeUndefined();
    expect(stickerForBadge('theme:liege:filtre')?.id).toBe('bons-filtres');
    expect(stickerForBadge('bonjour-cafe')?.id).toBe('bonjour-cafe');
  });
});
