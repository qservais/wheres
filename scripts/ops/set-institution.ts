import { run, required } from './_cli';
import { cafeStates, OpsError, setInstitution } from './ops';

run('set-institution --env dev|prod --cafe <id|slug> (--on|--off) --reason "<note interne>"', { cafe: { type: 'string' }, on: { type: 'boolean' }, off: { type: 'boolean' }, reason: { type: 'string' } }, 'confirmer',
  async ({ db, args }) => {
    if (Boolean(args.on) === Boolean(args.off)) throw new OpsError('--on ou --off (un seul)');
    const c = await setInstitution(db, required(args.cafe, 'cafe'), Boolean(args.on), required(args.reason, 'reason'));
    return { id: c.id, slug: c.slug, institutionAt: c.institutionAt, institutionReason: c.institutionReason };
  },
  ({ db, args }) => cafeStates(db, [required(args.cafe, 'cafe')]));
