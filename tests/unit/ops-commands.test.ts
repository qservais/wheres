import { describe, expect, it } from 'vitest';
import pkg from '../../package.json';

const files = import.meta.glob<string>('../../scripts/**/*.{ts,mjs}', { query: '?raw', import: 'default', eager: true });
const code = Object.fromEntries(Object.entries(files).map(([p, s]) => [p.replace('../../scripts/', ''), s.replace(/^\s*(\/\/|\*|\/\*).*$/gm, '')]));
const having = (re: RegExp) => Object.keys(code).filter((f) => re.test(code[f])).sort();
const list = [...files['../../scripts/ops/ops.ts'].match(/A_CONFIRMER = \[([^\]]+)\]/)![1].matchAll(/'([a-z-]+)'/g)].map((m) => m[1]).sort();

describe('commandes de production', () => {
  it('chaque commande à confirmer passe par wc.ts, et aucune n’a d’option pour s’en passer', () => {
    expect(having(/'confirmer'/).filter((f) => f.startsWith('ops/') && f !== 'ops/_cli.ts').map((f) => f.slice(4, -3))).toEqual(list);
    expect(having(/confirmWith\(/)).toEqual(['wc.ts']);
    expect(having(/\b(apply|code): \{ type/)).toEqual(['wc.ts']);
    expect(having(/confirmed: true/)).toEqual(['ops/ops.ts']); // préparation d'une base d'essai
    expect(having(/\b(setCafeStatus|publishCafe)\(/)).toEqual(['e2e-prepare.ts', 'ops/ops.ts']);
  });
  it('supprimer toutes les variantes demande une confirmation, les refaire non', () => {
    expect(code['ops/media-variants.ts']).toContain("(args) => (args.delete ? 'confirmer' : 'courante')");
  });
  it('ce qui écrit sans confirmation est connu et n’est pas éditorial', () => {
    expect(having(/'courante'/)).toEqual(['ops/_cli.ts', 'ops/match-place.ts', 'ops/media-variants.ts', 'wc.ts']);
  });
  it('aucune connexion directe à la production hors du socle', () => {
    expect(having(/getPlatformProxy/)).toEqual(['e2e-prepare.ts', 'ops/_cli.ts']);
    expect(having(/\bconnect\(/).filter((f) => f !== 'ops/_cli.ts')).toEqual(['demo-accueil.ts', 'ops/copie-locale.ts', 'ops/qr-cafe.ts']);
    expect(code['demo-accueil.ts'].match(/\bconnect\([^)]*\)/g)).toEqual(["connect('dev')"]); // la démonstration n'écrit que dans la base de son dossier
    expect(code['ops/qr-cafe.ts']).toContain('{ lecture: true }');
    expect(code['ops/copie-locale.ts']).toContain("connect('prod', { lecture: true })");
    expect(having(/--remote|remoteBindings/)).toEqual(['ops/_cli.ts']);
    for (const s of [pkg.scripts['db:migrate:prod'], pkg.scripts.deploy]) expect(s).toMatch(/^npx tsx scripts\/ops\/_released\.ts && /);
  });
});
