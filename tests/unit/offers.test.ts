import { describe, expect, it } from 'vitest';
import { activeBonsOf, bonState, lastDay, offerCafe, offerText } from '../../src/lib/offers';
import { ownedSticker, PARTNER_STICKERS, partnerStickerOf, STICKERS } from '../../src/lib/stickers';

describe('texte des offres', () => {
  it('jamais d’espace avant %, insécables comprises ; vrai signe moins', () => {
    for (const sp of ['', ' ', '\u00a0', '\u202f', '  ']) expect(offerText(`-5${sp}% sur ta commande`)).toBe('−5% sur ta commande');
    expect(offerText('−12,5 % dès 10 €')).toBe('−12,5% dès 10 €');
    expect(offerText('Café offert, 10-12 h')).toBe('Café offert, 10-12 h');
  });
  it('nom du café : l’antenne après un point médian', () => {
    expect(offerCafe('The Coffee Liège (Yosh Club)')).toBe('The Coffee Liège\u00a0· Yosh\u00a0Club');
    expect(offerCafe('Grain')).toBe('Grain');
  });
  it('état d’un bon : utilisé, expiré à l’instant de fin, sinon actif', () => {
    const now = new Date('2027-01-10T12:00:00Z');
    expect(bonState({ usedAt: null, endsAt: null }, now)).toBe('active');
    expect(bonState({ usedAt: null, endsAt: now }, now)).toBe('expired');
    expect(bonState({ usedAt: now, endsAt: now }, now)).toBe('used');
    expect(lastDay(new Date('2027-01-31T23:00:00Z'), 'fr')).toBe('31 janvier 2027'); // minuit à Bruxelles, exclu
  });
  it('bons d’une offre : seuls ceux encore à utiliser comptent, jamais ceux d’une autre offre', () => {
    const now = new Date('2027-01-10T12:00:00Z'), past = new Date('2027-01-01T00:00:00Z');
    const mine = [
      { id: 'a', offerId: 'o1', usedAt: null, endsAt: null },
      { id: 'b', offerId: 'o1', usedAt: past, endsAt: null },
      { id: 'c', offerId: 'o1', usedAt: null, endsAt: past },
      { id: 'd', offerId: 'o2', usedAt: null, endsAt: null },
      { id: 'e', offerId: 'o1', usedAt: null, endsAt: new Date('2027-02-01T00:00:00Z') },
    ];
    expect(activeBonsOf(mine, 'o1', now).map((r) => r.id)).toEqual(['a', 'e']);
    expect(activeBonsOf(mine, 'o3', now)).toEqual([]);
    expect(activeBonsOf([], 'o1', now)).toEqual([]);
  });
});

describe('stickers partenaires', () => {
  it('un seul par café, ids distincts des stickers du kit', () => {
    expect(new Set(PARTNER_STICKERS.map((s) => s.cafeId)).size).toBe(PARTNER_STICKERS.length);
    expect(new Set([...PARTNER_STICKERS, ...STICKERS].map((s) => s.id)).size).toBe(PARTNER_STICKERS.length + STICKERS.length);
    expect(partnerStickerOf('k1')).toBeUndefined();
    expect(ownedSticker('inconnu')).toBeUndefined();
    expect(ownedSticker('moka')?.info.name).toBe('Moka');
  });
});
