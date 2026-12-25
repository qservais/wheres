// Gérer le guide en discutant : une seule commande, mode d'emploi dans docs/gestion.md. Sans option, elle simule et n'écrit rien.
import path from 'node:path';
import { OpsError } from '../src/domain/cafe-ops';
import { execute, history, simulate, type Args } from '../src/domain/ops/engine';
import { wholeNumber } from '../src/domain/ops/limits';
import { LECTURES } from '../src/domain/ops/lecture';
import { OPERATIONS } from '../src/domain/ops/operations';
import { confirmLine, confirmWith, run } from './ops/_cli';
import { A_CONFIRMER } from './ops/ops';

const USAGE = [
  'npx tsx scripts/wc.ts <commande> [--env prod] : simule', '  … --apply : exécute une opération simple', '  confirmer <code> <même commande> : exécute une opération sensible, après le oui de Quentin',
  `  confirmer <code> <commande de scripts/ops> : ${A_CONFIRMER.join(', ')}`,
  '  historique [--cafe <slug>] [--limite 20]', ...LECTURES.map((o) => `  ${o.usage}   [lecture]`), ...OPERATIONS.map((o) => `  ${o.usage}${o.sensitive ? '   [sensible]' : ''}`),
].join('\n');

// La demande d'accord de Claude Code reconnaît le début de la commande : « confirmer » doit donc être le premier mot.
if (process.argv.includes('confirmer') && process.argv[2] !== 'confirmer') { console.error('✗ « confirmer » se place juste après wc.ts.'); process.exit(2); }
const script = process.argv[2] === 'confirmer' ? A_CONFIRMER.find((n) => n === process.argv[4]) : undefined;
if (script) {
  // La même commande, relue puis exécutée ici : elle n'a pas d'autre entrée pour écrire.
  confirmWith(process.argv[3]);
  process.argv = [process.argv[0], path.join(import.meta.dirname, `ops/${script}.ts`), ...process.argv.slice(5)];
  await import(`./ops/${script}.ts`);
} else await engine();

async function engine() {
  const names = new Set(['cafe', ...[...OPERATIONS, ...LECTURES].flatMap((o): readonly string[] => o.options)]);
  await run(USAGE, { apply: { type: 'boolean' }, limite: { type: 'string' }, ...Object.fromEntries([...names].map((n) => [n, { type: 'string' as const }])) }, (args, [first, second]) => (LECTURES.some((l) => l.name === `${first} ${second}`) ? 'lecture' : first === 'confirmer' || (args.apply && first !== 'historique') ? 'courante' : 'lecture'), async ({ db, env, args, positionals }) => {
    if (positionals[0] === 'historique') return history(db, { cafe: args.cafe as string | undefined, limit: wholeNumber((args.limite as string | undefined) ?? 20, 90, 'limite') });
    const confirm = positionals[0] === 'confirmer', code = confirm ? positionals[1] : undefined, name = positionals.slice(confirm ? 2 : 0).join(' ');
    const read = !confirm && LECTURES.find((l) => l.name === name);
    if (read) return read.read(db, args as Args, new Date());
    const op = OPERATIONS.find((o) => o.name === name);
    if (!op) throw new OpsError(`Commande inconnue : ${name || '(vide)'}\n${USAGE}`);
    if (confirm && !/^[0-9a-f]{4}-[0-9a-f]{8}$/.test(code ?? '')) throw new OpsError('Le code de la simulation est requis : confirmer <code> <même commande>');
    const given = Object.fromEntries([...names].filter((n) => args[n] !== undefined).map((n) => [n, args[n]])) as Args;
    const extra = Object.keys(given).filter((n) => !op.options.includes(n));
    if (extra.length) throw new OpsError(`Option sans effet ici : --${extra.join(', --')}\n${op.usage}`);
    // Chargé seulement pour une photo : le traitement d'image et le navigateur sont lourds.
    const files = name.startsWith('photo ') || name === 'annuler' ? await import('./photos/fichiers') : null, file = files ? await files.lire(name, given) : null, target = args.env as string;
    const seen = await simulate(db, op, given, target), extraOut = file ? { fichier: file.note } : {};
    if (!confirm && !args.apply) return { ...seen, ...extraOut, ...(seen.code ? { confirmer: confirmLine(seen.code, process.argv.slice(2)) } : {}) };
    if (!confirm && seen.sensible && !seen.inchange) throw new OpsError('Opération sensible : lance d’abord la simulation, montre-la, puis confirme avec son code.');
    // Un envoi suivi d'un échec laisse des fichiers sans ligne en base : jamais servis, et relancer les reprend.
    await files?.avant(db, env.MEDIA, name, given, seen, file);
    const done = await execute(db, op, given, { channel: 'mac', code, target });
    await files?.apres(db, env.MEDIA, name, given);
    return { ...done, ...extraOut };
  });
}
