import { run, required } from './_cli';
import { cafeStates, suppressPopular } from './ops';

run('suppress-popular --env dev|prod --cafe <id|slug> [--restore] --reason "<note interne>"  (retire le badge « Chouchou du coin »)', { cafe: { type: 'string' }, restore: { type: 'boolean' }, reason: { type: 'string' } }, 'confirmer',
  async ({ db, args }) => {
    const c = await suppressPopular(db, required(args.cafe, 'cafe'), !args.restore, required(args.reason, 'reason'));
    return { id: c.id, slug: c.slug, popularSuppressedAt: c.popularSuppressedAt };
  },
  ({ db, args }) => cafeStates(db, [required(args.cafe, 'cafe')]));
