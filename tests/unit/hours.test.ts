import { describe, expect, it } from 'vitest';
import { groupClosed, hour, slot } from '../../src/lib/hours';

describe('heures affichées', () => {
  it('français : espaces fines insécables, jamais coupé', () => {
    expect(hour('09:00')).toBe('09\u202Fh\u202F00');
    expect(slot({ opens: '09:00', closes: '15:30' })).toBe('09\u202Fh\u202F00–15\u202Fh\u202F30');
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
