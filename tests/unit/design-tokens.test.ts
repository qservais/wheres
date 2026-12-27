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
  it('les fichiers Swift et Kotlin générés sont à jour (node scripts/design-tokens.mjs)', () => {
    expect(swiftFile).toBe(swift(tokens));
    expect(kotlinFile).toBe(kotlin(tokens));
  });
});
