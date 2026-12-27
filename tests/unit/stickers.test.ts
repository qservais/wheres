import { describe, expect, it } from 'vitest';
import { backCopy, backState } from '../../src/lib/rebonjour';
import { badgeArtSrc, BADGE_STICKERS, CITY_COMPLETE_STICKERS, crownVisual, PARTNER_STICKERS, STICKERS, stickerForBadge } from '../../src/lib/stickers';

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

describe('« Rebonjour ! » : état de la feuille du second passage', () => {
  const MIN = 60_000;
  const first = +new Date('2026-12-21T08:10:00Z'); // 9 h 10 à Bruxelles
  it('trop tôt jusqu’à 119 minutes, prêt à 120', () => {
    expect(backState(first, false, first + 119 * MIN)).toBe('early');
    expect(backState(first, false, first + 120 * MIN)).toBe('ready');
  });
  it('dit l’heure du premier tampon et celle du retour, au format de la maison', () => {
    const { text } = backCopy('early', first);
    expect(text).toContain('09\u202Fh\u202F10');
    expect(text).toContain('11\u202Fh\u202F10');
  });
  it('premier tampon à 22 h ou après : les 2 h tombent demain, et minuit remet tout à zéro', () => {
    const late = +new Date('2026-12-21T21:00:00Z'); // 22 h pile : 2 h plus tard, c'est minuit
    expect(backState(late - MIN, false, late)).toBe('early');
    expect(backState(late, false, late + MIN)).toBe('tomorrow');
    expect(backState(late, false, late + 120 * MIN)).toBe('stale');
  });
  it('sticker déjà gagné : plus de bouton, le journal', () => {
    expect(backState(first, true, first + 300 * MIN)).toBe('held');
    expect(backCopy('held', first)).toMatchObject({ journal: true });
    expect(backCopy('ready', first)).toMatchObject({ go: true });
    expect(backCopy('tomorrow', first).go).toBeUndefined();
  });
  it('a son dessin', () => expect(badgeArtSrc('rebonjour')).toBe('/brand/stickers/49-rebonjour.svg'));
});

describe('visuel d’une couronne sur le profil', () => {
  const tasse = { src: '/brand/ornaments/tasse-couronnee.svg', size: 44 };
  const partner = PARTNER_STICKERS[0];
  it('sans offre : la tasse couronnée', () => expect(crownVisual('cafe-sans-offre', new Set())).toEqual(tasse));
  it('offre active sans sticker officiel : la tasse', () => expect(crownVisual('cafe-sans-sticker', new Set(['cafe-sans-sticker']))).toEqual(tasse));
  it('offre active avec sticker officiel : le sticker, en 60 px', () => expect(crownVisual(partner.cafeId, new Set([partner.cafeId]))).toEqual({ src: `/brand/${partner.file}`, size: 60 }));
  it('offre terminée : retour à la tasse', () => expect(crownVisual(partner.cafeId, new Set())).toEqual(tasse));
});
