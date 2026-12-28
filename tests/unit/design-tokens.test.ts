import { describe, expect, it } from 'vitest';
import tokens from '../../design/tokens.json';
import swiftFile from '../../mobile/ios/App/Shared/DesignTokens.swift?raw';
import kotlinFile from '../../mobile/android/app/src/main/java/coffee/wheres/app/ui/DesignTokens.kt?raw';
import { kotlin, swift } from '../../scripts/design-tokens.mjs';

// Comme css-spaces.test.ts : un import direct d'un .css?raw arrive vide dans vitest.
const css = Object.values(import.meta.glob('../../src/styles/tokens.css', { query: '?raw', import: 'default', eager: true }) as Record<string, string>)[0];

/** Valeur d'une variable de tokens.css, première déclaration. */
const cssVar = (name: string) => new RegExp(`--${name}:\\s*([^;]+);`).exec(css)?.[1].trim();
/** « 54px » → 54, « 0.9375rem » → 15 (1rem = 16 px). */
const px = (v: string | undefined) => { const m = /^([\d.]+)(px|rem)$/.exec(v ?? ''); return m ? +m[1] * (m[2] === 'rem' ? 16 : 1) : NaN; };

/** color-mix(in oklab, a part, b), comme le navigateur : la valeur que Swift ne sait pas calculer est donc vérifiée, pas recopiée. */
const mixOklab = (a: string, b: string, part: number) => {
  const lab = (h: string) => {
    const [r, g, bl] = [1, 3, 5].map((i) => { const c = parseInt(h.slice(i, i + 2), 16) / 255; return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4; });
    const [l, m, s] = [0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * bl, 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * bl, 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * bl].map(Math.cbrt);
    return [0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s, 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s, 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s];
  };
  const B = lab(b), [L, A, Bb] = lab(a).map((v, i) => v * part + B[i] * (1 - part));
  const [l, m, s] = [L + 0.3963377774 * A + 0.2158037573 * Bb, L - 0.1055613458 * A - 0.0638541728 * Bb, L - 0.0894841775 * A - 1.291485548 * Bb].map((v) => v ** 3);
  return `#${[4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s, -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s, -0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s]
    .map((c) => Math.round(255 * (c <= 0.0031308 ? 12.92 * c : 1.055 * c ** (1 / 2.4) - 0.055)).toString(16).padStart(2, '0')).join('').toUpperCase()}`;
};

describe('valeurs de design partagées (design/tokens.json)', () => {
  it('les couleurs sont celles de tokens.css', () => {
    for (const [k, v] of Object.entries(tokens.color)) expect(cssVar(k)?.toUpperCase(), k).toBe(v);
  });
  it('les rôles pointent la même couleur que tokens.css', () => {
    for (const [k, v] of Object.entries(tokens.role)) { expect(cssVar(k), k).toBe(`var(--${v})`); expect(tokens.color).toHaveProperty(v); }
  });
  it('tailles, espacements et textes valent ceux de tokens.css', () => {
    for (const [k, v] of Object.entries({ ...tokens.size, ...tokens.space, ...tokens.text })) expect(px(cssVar(k)), k).toBe(v);
  });
  it('papier foncé, filet et courbe sont ceux de tokens.css', () => {
    expect(cssVar('paper-lo')).toBe('color-mix(in oklab, var(--paper) 93%, var(--espresso))');
    expect(mixOklab(tokens.color.crema, tokens.color.espresso, 0.93)).toBe(tokens.derived['paper-lo']);
    expect(cssVar('hairline')).toBe(`1px solid color-mix(in oklab, var(--ink) ${tokens.derived['hairline-alpha'] * 100}%, transparent)`);
    expect(/cubic-bezier\(([^)]+)\)/.exec(cssVar('ease-out') ?? '')?.[1].split(',').map(Number)).toEqual(tokens.motion['ease-out']);
  });
  it('les fichiers Swift et Kotlin générés sont à jour (node scripts/design-tokens.mjs)', () => {
    expect(swiftFile).toBe(swift(tokens));
    expect(kotlinFile).toBe(kotlin(tokens));
  });
});
