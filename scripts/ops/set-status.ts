import { run, required } from './_cli';
import { setCafeStatus } from './ops';

run('set-status --env dev|prod --cafe <id|slug> --status draft|to_verify|published|temp_closed|closed', { cafe: { type: 'string' }, status: { type: 'string' } },
  async ({ db, args }) => { const c = await setCafeStatus(db, required(args.cafe, 'cafe'), required(args.status, 'status') as never); return { id: c.id, slug: c.slug, status: c.status }; });
