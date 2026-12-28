// Génère les valeurs de design natives depuis design/tokens.json : `node scripts/design-tokens.mjs`.
// Le web garde src/styles/tokens.css, écrit à la main ; tests/unit/design-tokens.test.ts vérifie que les trois disent la même chose.
const HEAD = (cmd) => `// FICHIER GÉNÉRÉ, ne pas modifier à la main.\n// Source : design/tokens.json. Régénérer : ${cmd}\n`;
const CMD = 'node scripts/design-tokens.mjs';
const camel = (k) => k.replace(/-(\w)/g, (_, c) => c.toUpperCase());
const hex = (c) => c.slice(1).toUpperCase();
const rows = (o, line) => Object.entries(o).map(([k, v]) => `    ${line(camel(k), v)}`).join('\n');

export const OUTPUTS = {
  swift: 'mobile/ios/App/Shared/DesignTokens.swift',
  kotlin: 'mobile/android/app/src/main/java/coffee/wheres/app/ui/DesignTokens.kt',
};

/** Couleurs en 0xRRGGBB (UInt32), tailles en points (CGFloat). Sans SwiftUI, pour servir à l'app comme au widget. Porte aussi les valeurs que l'app iPhone est seule à lire (`derived`, `motion`, `native`). */
export const swift = (t) => `${HEAD(CMD)}
import CoreGraphics

enum DesignTokens {
    static let version = ${t.version}

    // Couleurs de marque, 0xRRGGBB.
${rows(t.color, (k, v) => `static let ${k}: UInt32 = 0x${hex(v)}`)}

    // Rôles.
${rows(t.role, (k, v) => `static let ${k} = ${camel(v)}`)}

    // Kit d'interface, en points.
${rows(t.size, (k, v) => `static let ${k}: CGFloat = ${v}`)}

    // Espacements, en points.
${rows(t.space, (k, v) => `static let ${k}: CGFloat = ${v}`)}

    // Tailles de texte de base, en points (à passer par Dynamic Type).
${rows(t.text, (k, v) => `static let ${k}: CGFloat = ${v}`)}

    // Valeurs dérivées de tokens.css (color-mix, filet).
    static let paperLo: UInt32 = 0x${hex(t.derived['paper-lo'])}
    static let hairlineAlpha: Double = ${t.derived['hairline-alpha']}

    // Courbe de la maison : cubic-bezier.
    static let easeOut: (x1: Double, y1: Double, x2: Double, y2: Double) = (${t.motion['ease-out'].join(', ')})

    // Propres à l'app iPhone : tailles en points, durées (t…) en secondes.
${rows(t.native, (k, v) => `static let ${k}: ${/^t[A-Z]/.test(k) ? 'Double' : 'CGFloat'} = ${v}`)}
}
`;

/** Couleurs en 0xAARRGGBB (Long, à passer à Color(...)), tailles en dp ou sp (Int). Sans Compose : compile seul. */
export const kotlin = (t) => `${HEAD(CMD)}
package coffee.wheres.app.ui

object DesignTokens {
    const val version: Int = ${t.version}

    // Couleurs de marque, 0xAARRGGBB.
${rows(t.color, (k, v) => `const val ${k}: Long = 0xFF${hex(v)}`)}

    // Rôles.
${rows(t.role, (k, v) => `const val ${k}: Long = ${camel(v)}`)}

    // Kit d'interface, en dp.
${rows(t.size, (k, v) => `const val ${k}: Int = ${v}`)}

    // Espacements, en dp.
${rows(t.space, (k, v) => `const val ${k}: Int = ${v}`)}

    // Tailles de texte de base, en sp.
${rows(t.text, (k, v) => `const val ${k}: Int = ${v}`)}
}
`;

// Lancé à la main seulement : le test importe les deux fonctions sans rien écrire.
if (globalThis.process?.argv?.[1]?.endsWith('design-tokens.mjs')) {
  const { mkdirSync, readFileSync, writeFileSync } = await import('node:fs');
  const { dirname } = await import('node:path');
  const root = new URL('..', import.meta.url);
  const tokens = JSON.parse(readFileSync(new URL('design/tokens.json', root), 'utf8'));
  for (const [kind, path] of Object.entries(OUTPUTS)) {
    const file = new URL(path, root);
    mkdirSync(dirname(file.pathname), { recursive: true });
    writeFileSync(file, { swift, kotlin }[kind](tokens));
    console.log(`écrit : ${path}`);
  }
}
