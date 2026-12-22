import { describe, expect, it } from 'vitest';
import { addDays } from '../../src/domain/secret-stickers';
import { confirmedDay, monday, weeklyStreak } from '../../src/domain/streak';

/** `n` lundis consécutifs à partir de `from`. */
const weeks = (from: string, n: number) => Array.from({ length: n }, (_, i) => addDays(from, 7 * i));

describe('série de semaines', () => {
  it('semaines consécutives, doublons et désordre permis ; la semaine va du lundi au dimanche', () => {
    expect(monday('2026-12-27')).toBe('2026-12-21'); // dimanche
    expect(monday('2026-12-28')).toBe('2026-12-28'); // lundi
    const days = ['2026-12-16', '2026-12-01', '2026-12-13', '2026-12-13', '2026-12-22']; // S49, S50 (dimanche), S51, S52
    expect(weeklyStreak(days, '2026-12-22')).toEqual({ current: 4, best: 4, joker: false, thisWeek: 1 });
  });

  it('changement d’année ISO : S52, S53 de 2026 puis S1 de 2027 se suivent', () => {
    expect(weeklyStreak(['2026-12-24', '2027-01-03', '2027-01-04'], '2027-01-06')).toMatchObject({ current: 3, best: 3 });
  });

  it('heure d’été et heure d’hiver : les semaines des changements d’heure se suivent', () => {
    expect(weeklyStreak(['2026-03-23', '2026-03-29', '2026-03-30'], '2026-03-30').current).toBe(2);
    expect(weeklyStreak(['2026-10-19', '2026-10-25', '2026-10-26'], '2026-10-27').current).toBe(2);
  });

  it('aucune visite, ou semaine en cours vide : rien ne casse', () => {
    expect(weeklyStreak([], '2026-12-22')).toEqual({ current: 0, best: 0, joker: false, thisWeek: 0 });
    // Validée la semaine dernière, rien encore cette semaine : la série attend, jusqu'au dimanche compris.
    expect(weeklyStreak(weeks('2026-11-30', 3), '2026-12-27')).toEqual({ current: 3, best: 3, joker: false, thisWeek: 0 });
  });

  it('semaine vide sans joker : la série repart, le record reste', () => {
    const days = [...weeks('2026-11-09', 3), '2026-12-07']; // 3 semaines, une vide, puis une
    expect(weeklyStreak(days, '2026-12-08')).toEqual({ current: 1, best: 3, joker: false, thisWeek: 1 });
    // Deux semaines vides derrière soi : plus de série en cours.
    expect(weeklyStreak(weeks('2026-11-09', 3), '2026-12-14')).toMatchObject({ current: 0, best: 3, joker: false });
  });

  it('joker : une semaine vide pardonnée par tranche de 4 semaines validées', () => {
    const four = weeks('2026-10-05', 4); // dernière validée : semaine du 26/10
    // Semaine du 02/11 vide, reprise le 09/11 : pardonnée, elle ne compte pas dans la série.
    expect(weeklyStreak([...four, '2026-11-09'], '2026-11-10')).toEqual({ current: 5, best: 5, joker: true, thisWeek: 1 });
    // Même trou vu depuis la semaine suivante, avant d'y être retourné : la série tient encore.
    expect(weeklyStreak(four, '2026-11-11')).toMatchObject({ current: 4, joker: true, thisWeek: 0 });
    // Deux semaines vides pour un seul joker : perdue.
    expect(weeklyStreak([...four, '2026-11-16'], '2026-11-16')).toMatchObject({ current: 1, best: 4, joker: false });
    // Un joker déjà dépensé ne sert pas deux fois : 4 validées, trou, 3 validées (7 = une seule tranche), trou.
    const spent = [...four, ...weeks('2026-11-09', 3), '2026-12-07'];
    expect(weeklyStreak(spent, '2026-12-07')).toMatchObject({ current: 1, best: 7, joker: false });
    // Avec une 8e semaine validée, la seconde tranche donne un second joker.
    expect(weeklyStreak([...four, ...weeks('2026-11-09', 4), '2026-12-14'], '2026-12-14')).toMatchObject({ current: 9, joker: true });
    // Le joker d'une vieille semaine vide ne s'affiche plus une fois la série repartie normalement.
    expect(weeklyStreak([...four, '2026-11-09', '2026-11-16'], '2026-11-16')).toMatchObject({ current: 6, joker: false });
  });

  it('une visite datée du futur n’avance rien', () => {
    expect(weeklyStreak(['2026-12-29'], '2026-12-22')).toMatchObject({ current: 0, thisWeek: 0 });
  });

  it('jour qui compte : celui de la confirmation, à l’heure de Bruxelles, été comme hiver', () => {
    // Dimanche 23 h 30 UTC en été = lundi 1 h 30 à Bruxelles : la visite valide la semaine suivante.
    expect(confirmedDay({ visitedOn: '2026-07-05', confirmedAt: new Date('2026-07-05T23:30:00Z') })).toBe('2026-07-06');
    expect(confirmedDay({ visitedOn: '2026-11-01', confirmedAt: new Date('2026-11-01T22:30:00Z') })).toBe('2026-11-01'); // hiver : 23 h 30
    // Une date ancienne choisie dans la feuille ne fabrique pas une semaine passée.
    expect(confirmedDay({ visitedOn: '2026-11-02', confirmedAt: new Date('2026-12-22T10:00:00Z') })).toBe('2026-12-22');
    expect(confirmedDay({ visitedOn: '2026-11-02', confirmedAt: null })).toBe('2026-11-02'); // confirmations d'avant confirmed_at
  });
});
