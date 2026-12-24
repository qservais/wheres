import { run, required } from './_cli';
import { publishable, statusByCode } from './ops';

run('publish-cafe --env dev|prod --cafe <id|slug> [--force] [--code <code>]  (sans --code : simule ; refuse un doublon probable sans --force)', { cafe: { type: 'string' }, force: { type: 'boolean' }, code: { type: 'string' } },
  async ({ db, args }) => statusByCode(db, (await publishable(db, required(args.cafe, 'cafe'), Boolean(args.force))).slug, 'published', { code: args.code as string | undefined, target: args.env as string }),
  (args) => !args.code);
