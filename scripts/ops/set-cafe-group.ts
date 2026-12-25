import { run, required } from './_cli';
import { groupStates, OpsError, setCafeGroup } from './ops';

// Enseigne multi-adresses (affichage seulement : chaque adresse reste un café distinct). Même ville obligatoire.
run('set-cafe-group --env dev|prod --cafes <id|slug>,<id|slug> (--group <slug> [--name "<nom>"] | --clear)', { cafes: { type: 'string' }, group: { type: 'string' }, name: { type: 'string' }, clear: { type: 'boolean' } }, 'confirmer',
  async ({ db, args }) => {
    const refs = required(args.cafes, 'cafes').split(',').map((s) => s.trim()).filter(Boolean);
    if (Boolean(args.clear) === Boolean(args.group)) throw new OpsError('--group ou --clear (un seul)');
    return setCafeGroup(db, refs, args.clear ? null : { slug: String(args.group), name: args.name as string | undefined });
  },
  ({ db, args }) => groupStates(db, required(args.cafes, 'cafes').split(',').map((s) => s.trim()).filter(Boolean), args.group as string | undefined));
