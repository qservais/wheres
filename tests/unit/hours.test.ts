import { describe, expect, it } from 'vitest';
import { hour, slot } from '../../src/lib/hours';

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
