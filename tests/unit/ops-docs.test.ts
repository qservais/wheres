import { describe, expect, it } from 'vitest';
import { LECTURES } from '../../src/domain/ops/lecture';
import { OPERATIONS } from '../../src/domain/ops/operations';
import doc from '../../docs/gestion.md?raw';
import ops from '../../scripts/ops/ops.ts?raw';

const skills = import.meta.glob<string>('../../.claude/skills/*/SKILL.md', { query: '?raw', import: 'default', eager: true });

describe('mode d’emploi de la gestion', () => {
  it('chaque opération et chacune de ses options y figurent, et il ne cite que des commandes existantes', () => {
    for (const op of [...OPERATIONS, ...LECTURES]) for (const word of [`\`${op.name}\``, ...op.options.map((o) => `--${o}`)]) expect(doc, `${op.name} : ${word}`).toContain(word);
    const cited = [...doc.matchAll(/scripts\/wc\.ts (?:confirmer <code> )?([a-z-]+(?: [a-z]+)?)/g)].map((m) => m[1]);
    const scripts = [...ops.match(/A_CONFIRMER = \[([^\]]+)\]/)![1].matchAll(/'([a-z-]+)'/g)].map((m) => m[1]);
    for (const n of scripts) expect(doc).toContain(`\`${n}\``);
    expect(cited.length).toBeGreaterThan(0);
    const known = new Set<string>([...OPERATIONS, ...LECTURES].map((o) => o.name)), groups = [...new Set([...known].filter((n) => n.includes(' ')).map((n) => n.split(' ')[0]))].join('|');
    for (const [file, text] of Object.entries(skills)) for (const m of text.matchAll(new RegExp('`((?:' + groups + ') [a-z]+)', 'g'))) expect(known.has(m[1]), `${file} : ${m[1]}`).toBe(true);
    for (const c of cited) expect(['historique', 'confirmer', ...[...OPERATIONS, ...LECTURES].map((o) => o.name), ...scripts]).toContain(c);
  });
});
