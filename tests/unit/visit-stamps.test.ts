import { describe, expect, it } from 'vitest';
import { getStamp, parseDateOnly, stableHash, STAMP_MATRICES } from '../../src/lib/visit-stamps';
import { formatStampDate, renderStamp, STAMP_INKS, type StampTemplate } from '../../src/lib/stamp-renderer';
import raw from '../../src/lib/stamp-templates.json';
const t = raw as StampTemplate[];

describe('visit-stamps (matrices V8)', () => {
  it('même visite = même cachet, quelle que soit la date affichée', () => {
    const a = getStamp({ cafeId: 'cafe-1', visitId: 'v1', localDate: '2026-12-20' });
    const b = getStamp({ cafeId: 'cafe-2', visitId: 'v1', localDate: '2025-03-01' });
    expect(b.matrix).toBe(a.matrix);
    expect(b.src.split('.')[1]).toBe(a.src.split('.')[1]);
    expect(b.tilt).toBe(a.tilt);
  });

  it('correspondance stable avec les 6 cadres V7 (hash % 6 inchangé)', () => {
    const old = ['oval', 'ticket', 'arch', 'square', 'flag', 'capsule'];
    const now = { oval: 'oval', ticket: 'ticket', arch: 'arch', square: 'box', flag: 'flag', capsule: 'roundrect' } as Record<string, string>;
    for (let i = 0; i < 60; i++) {
      const s = getStamp({ visitId: `v-${i}`, localDate: '2026-12-20' });
      expect(s.matrix).toBe(now[old[stableHash(`v-${i}`) % 6]]);
      expect(Math.abs(s.tilt)).toBeLessThanOrEqual(6);
      expect(STAMP_MATRICES).toContain(s.matrix);
    }
  });

  it('URL : date locale du passage, mois pour un souvenir au mois, x si inconnue', () => {
    expect(getStamp({ visitId: 'v1', localDate: '2026-12-20' }).src).toMatch(/^\/api\/stamp\/[a-z]+\.[0-2]\.2026-12-20\.fr\.svg$/);
    const m = getStamp({ visitId: 'v1', localDate: '2025-11-01', precision: 'month' });
    expect(m.src).toContain('.2025-11.fr.svg');
    expect(m.dateTime).toBe('2025-11');
    for (const localDate of [null, '', '2026-02-29']) {
      const s = getStamp({ cafeId: 'c', localDate });
      expect(s.src).toContain('.x.fr.svg');
      expect(s.dateTime).toBeNull();
      expect(s.label).toBe('Date inconnue');
    }
  });

  it('repli sur l’id du café, erreur sans aucun id', () => {
    expect(getStamp({ cafeId: 'v9', localDate: '2026-12-20' }).src).toBe(getStamp({ visitId: 'v9', localDate: '2026-12-20' }).src);
    expect(() => getStamp({ localDate: '2026-12-20' })).toThrow(TypeError);
  });

  it('bissextile et FNV-1a', () => {
    expect(parseDateOnly('2028-02-29')?.toISOString().slice(0, 10)).toBe('2028-02-29');
    expect(parseDateOnly('2026-02-29')).toBeNull();
    expect(stableHash('a')).toBe(0xe40c292c);
  });
});

// Port de tests/stamps.test.mjs du kit (sans node:fs : JSON importé).
describe('stamp-renderer', () => {
  it('10 matrices, ids attendus', () => {
    expect(t).toHaveLength(10);
    expect(t.map((x) => x.id).sort()).toEqual([...STAMP_MATRICES].sort());
  });
  it('dates locales, mois, inconnues', () => {
    expect(formatStampDate('2026-12-20', 'fr')).toEqual(['20 DÉC.', '2026']);
    expect(formatStampDate('2026-01-01', 'fr')).toEqual(['01 JANV.', '2026']);
    expect(formatStampDate('2025-11', 'fr')).toEqual(['NOV.', '2025']);
    expect(formatStampDate('2026-02-31', 'fr')).toEqual(['DATE', 'INCONNUE']);
    expect(formatStampDate(null, 'fr')).toEqual(['DATE', 'INCONNUE']);
    expect(formatStampDate(null, 'en')).toEqual(['DATE', 'UNKNOWN']);
  });
  it('10 formes × 4 langues : masque résolu, date, pas d’undefined, encre du kit', () => {
    for (const locale of ['fr', 'nl', 'en', 'es']) for (const x of t) {
      const svg = renderStamp(t, { templateId: x.id, ink: STAMP_INKS[1], localDate: '2026-12-20', locale, instanceId: `t-${locale}-${x.id}` });
      expect(svg).toContain('mask="url(#wc-ink-');
      expect(svg).not.toContain('__MASK__');
      expect(svg).toContain('2026');
      expect(svg).not.toContain('undefined');
      expect(svg).toContain('fill="#2044B8"');
    }
  });
  it('masque unique par instance, encre hors kit refusée, rotation posée par la page', () => {
    const a = renderStamp(t, { templateId: 'oval', ink: '#A72E21', localDate: '2026-12-20', instanceId: 'a', rotation: 0 });
    const b = renderStamp(t, { templateId: 'oval', ink: '#A72E21', localDate: '2026-12-20', instanceId: 'b', rotation: 0 });
    expect(a).not.toBe(b);
    expect(a).toContain('rotate(0 180 106)');
    expect(renderStamp(t, { templateId: 'oval', ink: '#1E4A37', localDate: null, instanceId: 'c' })).not.toMatch(/#1E4A37/i);
    expect(renderStamp(t, { templateId: 'oval', ink: '#A72E21', localDate: null, instanceId: 'c' })).toContain('>INCONNUE<');
  });
});
