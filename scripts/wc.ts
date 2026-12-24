// Gérer le guide en discutant : une seule commande, mode d'emploi dans docs/gestion.md. Sans option, elle simule et n'écrit rien.
import { OpsError } from '../src/domain/cafe-ops';
import { OPERATIONS } from '../src/domain/ops/cafes';
import { execute, history, simulate, type Args } from '../src/domain/ops/engine';
import { wholeNumber } from '../src/domain/ops/limits';
import { run } from './ops/_cli';

const USAGE = [
  'npx tsx scripts/wc.ts <commande> [--env prod] : simule', '  … --apply : exécute une opération simple', '  confirmer <code> <même commande> : exécute une opération sensible, après le oui de Quentin',
  '  historique [--cafe <slug>] [--limite 20]', ...OPERATIONS.map((o) => `  ${o.usage}${o.sensitive ? '   [sensible]' : ''}`),
].join('\n');

// La demande d'accord de Claude Code reconnaît le début de la commande : « confirmer » doit donc être le premier mot.
if (process.argv.includes('confirmer') && process.argv[2] !== 'confirmer') { console.error('✗ « confirmer » se place juste après wc.ts.'); process.exit(2); }
const names = new Set(['cafe', ...OPERATIONS.flatMap((o) => o.options)]);
run(USAGE, { apply: { type: 'boolean' }, limite: { type: 'string' }, ...Object.fromEntries([...names].map((n) => [n, { type: 'string' as const }])) }, async ({ db, args, positionals }) => {
  if (positionals[0] === 'historique') return history(db, { cafe: args.cafe as string | undefined, limit: wholeNumber((args.limite as string | undefined) ?? 20, 90, 'limite') });
  const confirm = positionals[0] === 'confirmer', code = confirm ? positionals[1] : undefined, name = positionals.slice(confirm ? 2 : 0).join(' ');
  const op = OPERATIONS.find((o) => o.name === name);
  if (!op) throw new OpsError(`Commande inconnue : ${name || '(vide)'}\n${USAGE}`);
  if (confirm && !/^[0-9a-f]{4}-[0-9a-f]{8}$/.test(code ?? '')) throw new OpsError('Le code de la simulation est requis : confirmer <code> <même commande>');
  const given = Object.fromEntries([...names].filter((n) => args[n] !== undefined).map((n) => [n, args[n]])) as Args;
  const extra = Object.keys(given).filter((n) => !op.options.includes(n));
  if (extra.length) throw new OpsError(`Option sans effet ici : --${extra.join(', --')}\n${op.usage}`);
  if (!confirm && !args.apply) return simulate(db, op, given, args.env as string);
  return execute(db, op, given, { channel: 'mac', code, target: args.env as string });
}, (args, positionals) => positionals[0] === 'historique' || (positionals[0] !== 'confirmer' && !args.apply));
