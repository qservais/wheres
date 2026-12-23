import { describe, expect, it } from 'vitest';
import { DRINK_MIN, yearInCafes, type YearVisit } from '../../src/domain/year';

let seq = 0;
/** Visite confirmée par défaut, consignée le jour même à midi (UTC). */
const v = (cafeId: string, visitedOn: string, o: Partial<YearVisit> = {}): YearVisit => {
  const at = new Date(`${visitedOn}T12:00:00Z`);
  const confirmation = o.confirmation ?? 'confirmed';
  return { cafeId, cafe: `Café ${cafeId}`, quartier: null, visitedOn, confirmation, retro: null, drink: null, createdAt: new Date(+at + seq++), confirmedAt: confirmation === 'confirmed' ? at : null, ...o };
};
const year = (visits: YearVisit[], badges: { badgeId: string; awardedAt: Date }[] = [], secrets: Date[] = [], today = '2026-12-23') => yearInCafes(2026, today, visits, badges, secrets);

describe('ton année en cafés', () => {
  it('aucune visite dans l’année : tout est absent, rien n’est inventé', () => {
    expect(year([v('a', '2025-12-31'), v('b', '2027-01-01')])).toEqual({
      year: 2026, visits: 0, cafes: 0, stamps: 0, quartiers: [], stickers: [], secrets: 0, top: null, month: null, streak: 0, drink: null, first: null,
    });
  });

  it('une seule visite : un café, un tampon, le premier café ; ni café le plus fréquenté, ni mois, ni série, ni boisson', () => {
    expect(year([v('a', '2026-12-20', { quartier: 'Outremeuse', drink: 'latte' })])).toEqual({
      year: 2026, visits: 1, cafes: 1, stamps: 1, quartiers: ['Outremeuse'], stickers: [], secrets: 0, top: null, month: null, streak: 0, drink: null,
      first: { cafe: 'Café a', on: '2026-12-20', monthOnly: false, kind: 'confirmed' },
    });
  });

  it('seules les visites confirmées sont des tampons ; déclarées et souvenirs datés comptent comme passages, un souvenir sans date n’entre pas dans l’année', () => {
    const y = year([
      v('a', '2026-03-02'), v('b', '2026-03-09', { confirmation: 'declared' }), v('c', '2026-04-01', { confirmation: 'declared', retro: 'month' }),
      v('d', '2026-12-01', { confirmation: 'declared', retro: 'unknown' }),
    ]);
    expect([y.visits, y.cafes, y.stamps]).toEqual([3, 3, 1]);
  });

  it('quartiers : distincts, triés, sans les cafés qui n’en ont pas', () => {
    const y = year([v('a', '2026-01-05', { quartier: 'Outremeuse' }), v('b', '2026-01-06', { quartier: 'Guillemins' }), v('c', '2026-01-07', { quartier: 'Outremeuse' }), v('d', '2026-01-08')]);
    expect(y.quartiers).toEqual(['Guillemins', 'Outremeuse']);
  });

  it('café le plus fréquenté : au moins deux passages et seul en tête ; à égalité, pas d’écran', () => {
    expect(year([v('a', '2026-01-05'), v('a', '2026-02-05'), v('b', '2026-03-05')]).top).toEqual({ cafe: 'Café a', n: 2 });
    expect(year([v('a', '2026-01-05'), v('a', '2026-02-05'), v('b', '2026-03-05'), v('b', '2026-04-05')]).top).toBeNull();
    expect(year([v('a', '2026-01-05'), v('b', '2026-03-05')]).top).toBeNull();
  });

  it('mois le plus actif : seul en tête parmi plusieurs mois ; égalité ou mois unique, pas d’écran', () => {
    expect(year([v('a', '2026-10-03'), v('b', '2026-10-10'), v('c', '2026-11-07')]).month).toEqual({ month: 10, n: 2 });
    expect(year([v('a', '2026-10-03'), v('c', '2026-11-07')]).month).toBeNull();
    expect(year([v('a', '2026-10-03'), v('b', '2026-10-10')]).month).toBeNull();
  });

  it(`boisson la plus prise : à partir de ${DRINK_MIN} visites qui en portent une, seule en tête, et jamais « autre »`, () => {
    const d = (...drinks: YearVisit['drink'][]) => year(drinks.map((drink, i) => v(`c${i}`, `2026-05-${String(i + 1).padStart(2, '0')}`, { drink }))).drink;
    expect(d('latte', 'latte')).toBeNull();
    expect(d('latte', 'latte', null, null)).toBeNull();
    expect(d('latte', 'latte', 'chai')).toEqual({ id: 'latte', n: 2 });
    expect(d('latte', 'latte', 'chai', 'chai')).toBeNull();
    expect(d('autre', 'autre', 'chai')).toBeNull();
    expect(d('latte', 'chai', 'matcha')).toBeNull();
  });

  it('série : la plus longue de l’année, d’après les visites confirmées ; une semaine seule n’est pas une série', () => {
    const weeks = ['2026-03-02', '2026-03-10', '2026-03-18', '2026-06-01', '2026-06-08'].map((d, i) => v(`c${i}`, d));
    expect(year(weeks).streak).toBe(3);
    expect(year(weeks.map((x) => ({ ...x, confirmation: 'declared' as const, confirmedAt: null }))).streak).toBe(0);
    expect(year([v('a', '2026-03-02'), v('b', '2026-06-01')]).streak).toBe(0);
    // Une série commencée l'an dernier ne compte que pour ses semaines de cette année.
    expect(year([v('z', '2025-12-22'), v('a', '2026-01-05'), v('b', '2026-01-12')]).streak).toBe(2);
  });

  it('premier café : le plus ancien passage daté, avec sa nature ; le même jour, l’ordre de confirmation départage', () => {
    expect(year([v('b', '2026-02-01'), v('a', '2026-01-10', { confirmation: 'declared' })]).first).toEqual({ cafe: 'Café a', on: '2026-01-10', monthOnly: false, kind: 'declared' });
    expect(year([v('b', '2026-01-10', { confirmedAt: new Date('2026-01-10T15:00:00Z') }), v('a', '2026-01-10', { confirmedAt: new Date('2026-01-10T09:00:00Z') })]).first?.cafe).toBe('Café a');
  });

  it('premier café, souvenir daté au mois près : annoncé seulement si rien d’autre ne tombe ce mois-là', () => {
    const memory = v('a', '2026-01-01', { confirmation: 'declared', retro: 'month' });
    expect(year([memory, v('b', '2026-02-03')]).first).toEqual({ cafe: 'Café a', on: '2026-01-01', monthOnly: true, kind: 'souvenir' });
    expect(year([memory, v('b', '2026-01-20')]).first).toBeNull();
    expect(year([memory, v('a', '2026-01-20')]).first?.cafe).toBe('Café a');
  });

  it('stickers et secrets : ceux obtenus dans l’année à l’heure de Bruxelles, du plus récent au plus ancien', () => {
    const y = year([v('a', '2026-01-05')], [
      { badgeId: 'first-sip', awardedAt: new Date('2026-01-05T10:00:00Z') },
      { badgeId: 'bronze:liege', awardedAt: new Date('2026-06-01T10:00:00Z') },
      { badgeId: 'vieux', awardedAt: new Date('2025-12-31T22:59:59Z') }, // 23 h 59 à Bruxelles le 31 décembre 2025
      { badgeId: 'minuit', awardedAt: new Date('2025-12-31T23:00:00Z') }, // minuit à Bruxelles : déjà 2026
      { badgeId: 'demain', awardedAt: new Date('2026-12-31T23:30:00Z') }, // 0 h 30 à Bruxelles le 1er janvier 2027
    ], [new Date('2026-07-01T00:00:00Z'), new Date('2026-12-31T23:30:00Z')]);
    expect(y.stickers).toEqual(['bronze:liege', 'first-sip', 'minuit']);
    expect(y.secrets).toBe(1);
  });
});
