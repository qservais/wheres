import { describe, expect, it } from 'vitest';
import { cafeBadges, isNew, popularCafeIdsFrom } from '../../src/domain/cafe-badges';

const now = new Date('2026-12-21T12:00:00Z');
const daysAgo = (d: number) => new Date(now.getTime() - d * 86_400_000);
const city = (n: number, cityId = 'lg') => Array.from({ length: n }, (_, i) => ({ id: `${cityId}${i}`, cityId, suppressed: false }));
const fans = (cafeId: string, n: number, prefix = 'u') => Array.from({ length: n }, (_, i) => ({ cafeId, userId: `${prefix}${i}` }));

describe('« Nouveau ! »', () => {
  it('dans la fenêtre de 60 jours', () => {
    expect(isNew(daysAgo(0), now)).toBe(true);
    expect(isNew(daysAgo(59), now)).toBe(true);
  });
  it('expire au 60e jour', () => {
    expect(isNew(daysAgo(60), now)).toBe(false);
    expect(isNew(daysAgo(400), now)).toBe(false);
  });
  it('date inconnue (import initial) : pas de badge', () => expect(isNew(null, now)).toBe(false));
  it('date future : pas de badge', () => expect(isNew(daysAgo(-1), now)).toBe(false));
});

describe('cafeBadges', () => {
  it('institution vraie / fausse', () => {
    expect(cafeBadges({ guidePublishedAt: null, institutionAt: daysAgo(3) }, false, now)).toEqual(['institution']);
    expect(cafeBadges({ guidePublishedAt: null, institutionAt: null }, false, now)).toEqual([]);
  });
  it('plusieurs statuts : ordre nouveau > institution > chouchou (la liste prend le premier)', () => {
    expect(cafeBadges({ guidePublishedAt: daysAgo(1), institutionAt: daysAgo(1) }, true, now)).toEqual(['new', 'institution', 'popular']);
    expect(cafeBadges({ guidePublishedAt: null, institutionAt: daysAgo(1) }, true, now)).toEqual(['institution', 'popular']);
    expect(cafeBadges({ guidePublishedAt: daysAgo(90), institutionAt: null }, true, now)).toEqual(['popular']); // « Nouveau » expiré
  });
});

describe('« Chouchou du coin »', () => {
  it('échantillon suffisant : top 10 % d’une ville de 20 cafés, ≥ 5 membres', () => {
    const signals = [...fans('lg0', 8), ...fans('lg1', 6), ...fans('lg2', 5)];
    expect(popularCafeIdsFrom(signals, city(20))).toEqual(new Set(['lg0', 'lg1'])); // 10 % de 20 = 2
  });
  it('égalité au seuil : les deux cafés gagnent', () => {
    const signals = [...fans('lg0', 7), ...fans('lg1', 6), ...fans('lg2', 6)];
    expect(popularCafeIdsFrom(signals, city(20))).toEqual(new Set(['lg0', 'lg1', 'lg2']));
  });
  it('échantillon insuffisant : moins de 5 membres distincts', () => {
    expect(popularCafeIdsFrom(fans('lg0', 4), city(20)).size).toBe(0);
  });
  it('dédupliqué par membre et par café (visite + « j’aime » du même membre = 1)', () => {
    const signals = [...fans('lg0', 4), ...fans('lg0', 4)];
    expect(popularCafeIdsFrom(signals, city(20)).size).toBe(0);
  });
  it('ville sous 20 cafés : aucun badge', () => {
    expect(popularCafeIdsFrom(fans('lg0', 50), city(19)).size).toBe(0);
  });
  it('par ville : une grande ville n’attribue rien aux cafés d’une petite', () => {
    const listed = [...city(20, 'lg'), ...city(5, 'na')];
    expect(popularCafeIdsFrom([...fans('lg0', 5), ...fans('na0', 9)], listed)).toEqual(new Set(['lg0']));
  });
  it('retrait admin : badge ôté sans libérer de place', () => {
    const listed = city(20).map((c) => (c.id === 'lg0' ? { ...c, suppressed: true } : c));
    const signals = [...fans('lg0', 9), ...fans('lg1', 8), ...fans('lg2', 7)];
    expect(popularCafeIdsFrom(signals, listed)).toEqual(new Set(['lg1']));
  });
});
