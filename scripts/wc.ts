// Gérer le guide en discutant : une seule commande, mode d'emploi dans docs/gestion.md. Sans option, elle simule et n'écrit rien.
import { execFileSync } from 'node:child_process';
import path from 'node:path';
import { OpsError } from '../src/domain/cafe-ops';
import { OPERATIONS } from '../src/domain/ops/cafes';
import { execute, history, simulate, type Args } from '../src/domain/ops/engine';
import { run } from './ops/_cli';

const USAGE = [
  'npx tsx scripts/wc.ts <commande> [--env prod] : simule', '  … --apply : exécute une opération simple', '  confirmer <code> <même commande> : exécute une opération sensible, après le oui de Quentin',
  '  historique [--cafe <slug>] [--limite 20]', ...OPERATIONS.map((o) => `  ${o.usage}${o.sensitive ? '   [sensible]' : ''}`),
].join('\n');

/** Jamais d'écriture en production avec une version en retard : ce dossier contient tout `main`, ou avance s'il le peut, ou s'arrête. */
function upToDate() {
  const git = (...a: string[]) => execFileSync('git', a, { cwd: path.resolve(import.meta.dirname, '..'), encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim();
  git('fetch', '-q', 'origin', 'main');
  if (git('rev-list', '--count', 'HEAD..origin/main') === '0') return;
  if (git('branch', '--show-current') !== 'main' || git('status', '--porcelain')) throw new OpsError('Ce dossier est en retard sur main et ne peut pas avancer seul (autre branche ou fichiers modifiés). Rien n’a été écrit.');
  git('merge', '-q', '--ff-only', 'origin/main');
  throw new OpsError('Le dossier était en retard : il vient d’être mis à jour. Rien n’a été écrit, relance la commande.');
}

// La demande d'accord de Claude Code reconnaît le début de la commande : « confirmer » doit donc être le premier mot.
if (process.argv.includes('confirmer') && process.argv[2] !== 'confirmer') { console.error('✗ « confirmer » se place juste après wc.ts.'); process.exit(2); }
const names = new Set(['cafe', ...OPERATIONS.flatMap((o) => o.options)]);
run(USAGE, { apply: { type: 'boolean' }, limite: { type: 'string' }, ...Object.fromEntries([...names].map((n) => [n, { type: 'string' as const }])) }, async ({ db, args, positionals }) => {
  if (positionals[0] === 'historique') return history(db, { cafe: args.cafe as string | undefined, limit: Number(args.limite ?? 20) || 20 });
  const confirm = positionals[0] === 'confirmer', code = confirm ? positionals[1] : undefined, name = positionals.slice(confirm ? 2 : 0).join(' ');
  const op = OPERATIONS.find((o) => o.name === name);
  if (!op) throw new OpsError(`Commande inconnue : ${name || '(vide)'}\n${USAGE}`);
  if (confirm && !/^[0-9a-f]{4}-[0-9a-f]{8}$/.test(code ?? '')) throw new OpsError('Le code de la simulation est requis : confirmer <code> <même commande>');
  const given = Object.fromEntries([...names].filter((n) => args[n] !== undefined).map((n) => [n, args[n]])) as Args;
  const extra = Object.keys(given).filter((n) => !op.options.includes(n));
  if (extra.length) throw new OpsError(`Option sans effet ici : --${extra.join(', --')}\n${op.usage}`);
  if (!confirm && !args.apply) return simulate(db, op, given, args.env as string);
  if (args.env === 'prod') upToDate();
  return execute(db, op, given, { channel: 'mac', code, target: args.env as string });
});
