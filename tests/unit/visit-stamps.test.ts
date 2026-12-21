import { describe, expect, it } from 'vitest';
import { getStamp, parseDateOnly, stableHash, topFontSize } from '../../src/lib/visit-stamps';

describe('visit-stamps', () => {
  it('même visite = même cachet, quelle que soit la date affichée ou la langue', () => {
    const a = getStamp({ cafeId: 'cafe-1', visitId: 'v1', localDate: '2026-12-20' });
    const b = getStamp({ cafeId: 'cafe-2', visitId: 'v1', localDate: '2025-03-01', locale: 'en-GB' });
    expect(b.file.split('/').pop()).toBe(a.file.split('/').pop());
    expect(b.ink).toBe(a.ink);
    expect(b.tilt).toBe(a.tilt);
  });

  it('dossier du cadre selon la langue : fr à la racine, nl/en/es dans leur sous-dossier', () => {
    const at = (locale: string) => getStamp({ visitId: 'v1', localDate: '2026-12-20', locale }).file;
    const name = at('fr-BE').split('/').pop();
    expect(at('fr-BE')).toBe(`/brand/visit-stamps/${name}`);
    expect(at('nl-BE')).toBe(`/brand/visit-stamps/nl/${name}`);
    expect(at('en-GB')).toBe(`/brand/visit-stamps/en/${name}`);
    expect(at('es')).toBe(`/brand/visit-stamps/es/${name}`);
    expect(at('de-DE')).toBe(`/brand/visit-stamps/${name}`);
  });

  it('repli sur l’id du café, erreur sans aucun id', () => {
    expect(getStamp({ cafeId: 'v9', localDate: '2026-12-20' }).file).toBe(getStamp({ visitId: 'v9', localDate: '2026-12-20' }).file);
    expect(() => getStamp({ localDate: '2026-12-20' })).toThrow(TypeError);
  });

  it('les visites reçoivent les six cadres du kit, rotation ±6° au plus', () => {
    const stamps = Array.from({ length: 60 }, (_, i) => getStamp({ visitId: `v-${i}`, localDate: '2026-12-20' }));
    expect(new Set(stamps.map((s) => s.file)).size).toBe(6);
    for (const s of stamps) expect(s.file).toMatch(/^\/brand\/visit-stamps\/(oval|ticket|arch|square|flag|capsule)\.svg$/);
    for (const s of stamps) expect(Math.abs(s.tilt)).toBeLessThanOrEqual(6);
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

  it('date inconnue : « DATE INCONNUE », aucun datetime', () => {
    for (const localDate of [null, '', '2026-02-29']) {
      const s = getStamp({ cafeId: 'c', localDate });
      expect(`${s.top} ${s.bottom}`).toBe('DATE INCONNUE');
      expect(s.dateTime).toBeNull();
    }
  });

  it('un mois long réduit la taille sans dépasser 38', () => {
    expect(topFontSize('20 DÉC.')).toBe(38);
    expect(topFontSize('12 SEPT.')).toBeLessThanOrEqual(38);
    expect(topFontSize('12 SEPT.') * 8 * 0.68).toBeLessThanOrEqual(196);
  });

  it('FNV-1a stable', () => {
    expect(stableHash('')).toBe(2166136261);
    expect(stableHash('a')).toBe(0xe40c292c);
  });
});
