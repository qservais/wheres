import { describe, expect, it } from 'vitest';
import { manies, monthLabel, pct, pickMonth, shareText, type MonthVisit } from '../../src/domain/manies';

// Issue 193. Données fictives. Heure d'hiver : 8 h UTC = 9 h à Bruxelles.
const v = (cafeId: string, on: string, over: Partial<MonthVisit> = {}): MonthVisit => ({ cafeId, cafe: cafeId.toUpperCase(), quartier: 'Outremeuse', visitedOn: on, confirmation: 'declared', retro: null, drink: null, confirmedAt: null, ...over });
const tampon = (cafeId: string, on: string, utc: string, over: Partial<MonthVisit> = {}) => v(cafeId, on, { confirmation: 'confirmed', confirmedAt: new Date(`${on}T${utc}:00Z`), ...over });

describe('mois vide et données manquantes', () => {
  it('aucun passage : tout est à zéro, aucune manie', () => {
    expect(manies('2026-12', [])).toMatchObject({ passages: 0, cafes: 0, nouveaux: 0, boisson: null, quartier: null, creneau: null });
    // Les passages d'un autre mois et un souvenir sans date (rangé au jour de sa saisie) ne remplissent pas le mois.
    expect(manies('2026-12', [v('a', '2026-11-30'), v('a', '2027-01-01'), v('b', '2026-12-10', { retro: 'unknown' })]).passages).toBe(0);
  });
  it('des passages sans boisson, sans heure et sans quartier : des chiffres, pas de manie', () => {
    const m = manies('2026-12', ['01', '08', '15'].map((d) => v('a', `2026-12-${d}`, { quartier: null })));
    expect(m).toMatchObject({ passages: 3, cafes: 1, nouveaux: 1, boisson: null, quartier: null, creneau: null });
  });
  it('moins de trois données : la part ne se dit pas', () => {
    const m = manies('2026-12', [tampon('a', '2026-12-01', '08:00', { drink: 'latte' }), tampon('a', '2026-12-02', '08:00', { drink: 'latte' })]);
    expect([m.boisson, m.quartier, m.creneau]).toEqual([null, null, null]);
  });
  it('« Autre » en tête ne nomme aucune boisson', () => {
    expect(manies('2026-12', ['01', '02', '03'].map((d) => v('a', `2026-12-${d}`, { drink: 'autre' }))).boisson).toBeNull();
  });
});

describe('parts et dénominateurs', () => {
  const mois = [
    tampon('a', '2026-12-01', '08:00', { drink: 'latte' }), tampon('a', '2026-12-08', '08:30', { drink: 'latte' }), tampon('b', '2026-12-09', '09:00', { drink: 'matcha' }),
    tampon('c', '2026-12-10', '14:00', { drink: 'latte', quartier: 'Le Carré' }), v('a', '2026-12-11'), v('d', '2026-12-01', { retro: 'month', quartier: 'Le Carré' }),
    v('a', '2026-10-03'), // avant le mois : « a » n'est pas un nouveau café
  ];
  const m = manies('2026-12', mois);
  it('compte les passages, les cafés et les nouveaux', () => {
    expect(m).toMatchObject({ passages: 6, cafes: 4, nouveaux: 3, jours: 5 });
  });
  it('boisson : part sur les boissons notées seulement', () => {
    expect(m.boisson).toMatchObject({ key: 'latte', label: 'Latte', n: 3, sur: 4 });
    expect(pct(m.boisson!)).toBe(75);
  });
  it('quartier : un souvenir au mois ne compte pas ; créneau : seulement les tampons du jour même', () => {
    expect(m.quartier).toEqual({ key: 'Outremeuse', n: 4, sur: 5 });
    expect(m.creneau).toEqual({ key: 'Le matin', n: 3, sur: 4 });
    // Un tampon confirmé un autre jour que celui de la visite n'a pas d'heure.
    const tard = manies('2026-12', ['01', '02', '03'].map((d) => v('a', `2026-12-${d}`, { confirmation: 'confirmed', confirmedAt: new Date('2026-12-20T08:00:00Z') })));
    expect(tard.creneau).toBeNull();
  });
  it('égalité en tête : rien n’est annoncé', () => {
    const e = manies('2026-12', [
      tampon('a', '2026-12-01', '08:00', { drink: 'latte' }), tampon('a', '2026-12-02', '15:00', { drink: 'matcha' }),
      tampon('b', '2026-12-03', '08:00', { drink: 'latte', quartier: 'Le Carré' }), tampon('b', '2026-12-04', '15:00', { drink: 'matcha', quartier: 'Le Carré' }),
    ]);
    expect([e.boisson, e.quartier, e.creneau]).toEqual([null, null, null]);
  });
});

describe('changement de mois et d’année', () => {
  it('décembre et janvier ne se mélangent pas', () => {
    const all = [v('a', '2026-12-31'), v('a', '2027-01-01'), v('b', '2027-01-02')];
    expect(manies('2026-12', all)).toMatchObject({ passages: 1, nouveaux: 1 });
    expect(manies('2027-01', all)).toMatchObject({ passages: 2, cafes: 2, nouveaux: 1 });
  });
  it('libellés, élision comprise dans le texte partagé', () => {
    expect(monthLabel('2027-01')).toBe('janvier 2027');
    expect(['2027-04', '2027-08', '2027-10', '2027-05'].map((x) => shareText(manies(x, [v('a', `${x}-02`)])).slice(0, 22))).toEqual(['Mon mois d’avril 2027 ', 'Mon mois d’août 2027 e', 'Mon mois d’octobre 202', 'Mon mois de mai 2027 e']);
  });
  it('mois demandé : le mois en cours à Bruxelles par défaut, jamais le futur ni une valeur mal écrite', () => {
    const nuit = new Date('2026-12-31T23:30:00Z'); // déjà le 1er janvier à Bruxelles
    expect(pickMonth(null, nuit)).toBe('2027-01');
    expect(pickMonth('2026-12', nuit)).toBe('2026-12');
    expect(['2027-02', '2026-13', '2026-1', '<script>'].map((x) => pickMonth(x, nuit))).toEqual(['2027-01', '2027-01', '2027-01', '2027-01']);
  });
});

describe('partage', () => {
  it('des chiffres et une boisson : ni café, ni quartier, ni créneau', () => {
    const m = manies('2026-12', [tampon('comptoir', '2026-12-01', '08:00', { drink: 'latte' }), tampon('comptoir', '2026-12-02', '08:00', { drink: 'latte' }), tampon('comptoir', '2026-12-03', '08:00', { drink: 'latte' })]);
    const text = shareText(m);
    expect(text).toBe('Mon mois de décembre 2026 en cafés : 3 passages dans 1 café, dont 1 nouveau. Ma boisson du mois : latte.');
    expect(m.quartier && m.creneau).toBeTruthy();
    for (const secret of ['COMPTOIR', 'Outremeuse', 'matin']) expect(text).not.toContain(secret);
  });
});
