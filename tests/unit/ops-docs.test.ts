import { describe, expect, it } from 'vitest';
import { OPERATIONS } from '../../src/domain/ops/cafes';
import doc from '../../docs/gestion.md?raw';

describe('mode d’emploi de la gestion', () => {
  it('chaque opération et chacune de ses options y figurent, et il ne cite que des commandes existantes', () => {
    for (const op of OPERATIONS) for (const word of [`\`${op.name}\``, ...op.options.map((o) => `--${o}`)]) expect(doc, `${op.name} : ${word}`).toContain(word);
    const cited = [...doc.matchAll(/scripts\/wc\.ts (?:confirmer <code> )?([a-z]+(?: [a-z]+)?)/g)].map((m) => m[1]);
    expect(cited.length).toBeGreaterThan(0);
    for (const c of cited) expect(['historique', ...OPERATIONS.map((o) => o.name)]).toContain(c);
  });
});
