import { run, required } from './_cli';
import { publishCafe } from './ops';

run('publish-cafe --env dev|prod --cafe <id|slug> [--force]  (refuse un doublon probable sans --force)', { cafe: { type: 'string' }, force: { type: 'boolean' } },
  async ({ db, args }) => { const c = await publishCafe(db, required(args.cafe, 'cafe'), { force: Boolean(args.force) }); return { id: c.id, slug: c.slug, status: c.status }; });
