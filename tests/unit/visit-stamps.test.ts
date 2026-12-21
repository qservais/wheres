import { describe, expect, it } from 'vitest';
import { getStamp, parseDateOnly, stableHash } from '../../src/lib/visit-stamps';

describe('visit-stamps', () => {
  it('même café = même cachet, quelle que soit la visite, la date ou la langue', () => {
    const a = getStamp({ cafeId: 'cafe-1', visitId: 'v1', localDate: '2026-12-20' });
    const b = getStamp({ cafeId: 'cafe-1', visitId: 'v2', localDate: '2025-03-01', locale: 'en-GB' });
    expect(b.file).toBe(a.file);
    expect(b.ink).toBe(a.ink);
    expect(b.tilt).toBe(a.tilt);
  });

  it('repli sur l’id de visite, erreur sans aucun id', () => {
    expect(getStamp({ visitId: 'v9', localDate: '2026-12-20' }).file).toBe(getStamp({ cafeId: 'v9', localDate: '2026-12-20' }).file);
    expect(() => getStamp({ localDate: '2026-12-20' })).toThrow(TypeError);
  });

  it('les cafés reçoivent des cadres variés, rotation ±4° au plus', () => {
    const stamps = Array.from({ length: 40 }, (_, i) => getStamp({ cafeId: `cafe-${i}`, localDate: '2026-12-20' }));
    expect(new Set(stamps.map((s) => s.file)).size).toBeGreaterThan(5);
    for (const s of stamps) expect(Math.abs(s.tilt)).toBeLessThanOrEqual(4);
  });

  it('format local « 20 DÉC. » / « 2026 », sans décalage de jour', () => {
    const s = getStamp({ cafeId: 'c', localDate: '2026-12-20' });
    expect(s.top).toBe('20 DÉC.');
    expect(s.bottom).toBe('2026');
    expect(s.dateTime).toBe('2026-12-20');
    expect(getStamp({ cafeId: 'c', localDate: '2026-01-01' }).top).toBe('01 JANV.');
    expect(getStamp({ cafeId: 'c', localDate: '2026-12-31' }).bottom).toBe('2026');
  });

  it('suit la langue', () => {
    expect(getStamp({ cafeId: 'c', localDate: '2026-12-20', locale: 'en-GB' }).top).toBe('20 DEC');
  });

  it('souvenir au mois : pas de jour affiché, datetime au mois', () => {
    const s = getStamp({ cafeId: 'c', localDate: '2025-11-01', precision: 'month' });
    expect(s.top).toBe('NOV.');
    expect(s.dateTime).toBe('2025-11');
  });

  it('bissextile : 2028-02-29 valide, 2026-02-29 invalide', () => {
    expect(parseDateOnly('2028-02-29')?.toISOString().slice(0, 10)).toBe('2028-02-29');
    expect(parseDateOnly('2026-02-29')).toBeNull();
    expect(parseDateOnly('2026-2-3')).toBeNull();
    expect(getStamp({ cafeId: 'c', localDate: '2028-02-29' }).top).toBe('29 FÉVR.');
  });

  it('date inconnue : cachet souvenir, « DATE INCONNUE », aucun datetime', () => {
    for (const localDate of [null, '', '2026-02-29']) {
      const s = getStamp({ cafeId: 'c', localDate });
      expect(s.file).toMatch(/1[12]-souvenir-(oval|ticket)\.svg$/);
      expect(`${s.top} ${s.bottom}`).toBe('DATE INCONNUE');
      expect(s.dateTime).toBeNull();
    }
  });

  it('FNV-1a stable', () => {
    expect(stableHash('')).toBe(2166136261);
    expect(stableHash('a')).toBe(0xe40c292c);
  });
});
