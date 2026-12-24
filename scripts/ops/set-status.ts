import { run, required } from './_cli';
import { statusByCode } from './ops';

run('set-status --env dev|prod --cafe <id|slug> --status draft|to_verify|published|temp_closed|closed [--code <code>]  (sans --code : simule)', { cafe: { type: 'string' }, status: { type: 'string' }, code: { type: 'string' } },
  async ({ db, args }) => statusByCode(db, required(args.cafe, 'cafe'), required(args.status, 'status') as never, { code: args.code as string | undefined, target: args.env as string }),
  (args) => !args.code);
