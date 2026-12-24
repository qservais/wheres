import { run, required } from './_cli';
import { publishable, statusPlan } from './ops';

run('publish-cafe --env dev|prod --cafe <id|slug> [--force]   (simule ; refuse un doublon probable sans --force ; `confirmer` donne la commande à lancer après le oui)', { cafe: { type: 'string' }, force: { type: 'boolean' } }, 'lecture',
  async ({ db, args }) => statusPlan(db, (await publishable(db, required(args.cafe, 'cafe'), Boolean(args.force))).slug, 'published', args.env as string));
