import { describe, expect, it } from 'vitest';
import { groupClosed, hour, slot, tight } from '../../src/lib/hours';

describe('heures affichées', () => {
  it('français : sans espace', () => {
    expect(hour('09:00')).toBe('9h');
    expect(slot({ opens: '09:00', closes: '15:30' })).toBe('9h–15h30');
  });
  it('texte libre : l’heure se resserre, la durée garde son espace', () => {
    expect(tight('Ouvert de 7 h 30 à 18 h, sept jours sur sept.')).toBe('Ouvert de 7h30 à 18h, sept jours sur sept.');
    expect(tight('de 12\u00A0h à 14\u202Fh')).toBe('de 12h à 14h');
    expect(tight('Lunch (jusqu’à 14 h 30)')).toBe('Lunch (jusqu’à 14h30)');
    expect(tight('au moins 2 h après, 3 habitués')).toBe('au moins 2 h après, 3 habitués');
  });
  it('autres langues : leur usage', () => {
    expect(hour('15:30', 'nl')).toBe('15:30');
    expect(hour('15:30', 'es')).toBe('15:30');
    expect(hour('15:30', 'en')).toMatch(/^0?3:30\sPM$/);
  });
});

describe('fermetures qui se suivent', () => {
  const f = (date: string, more = {}) => ({ date, closed: true, note: null, source: 'https://exemple.test/a', ...more });
  it('une seule ligne du premier au dernier jour, par-dessus le changement de mois et d’année', () => {
    expect(groupClosed([f('2026-12-30'), f('2026-12-31'), f('2027-01-01')])).toEqual([{ ...f('2026-12-30'), until: '2027-01-01' }]);
  });
  it('un trou, un jour ouvert, une autre source ou une autre note coupent la série', () => {
    const jours = [f('2026-12-26'), f('2026-12-28'), f('2026-12-29', { closed: false }), f('2026-12-30'), f('2026-12-31', { source: 'https://exemple.test/b' }), f('2027-01-01', { source: 'https://exemple.test/b', note: 'Nouvel An' })];
    expect(groupClosed(jours)).toEqual(jours);
  });
});
