import { run, required } from './_cli';
import { statusPlan } from './ops';

run('set-status --env dev|prod --cafe <id|slug> --status draft|to_verify|published|temp_closed|closed   (simule ; `confirmer` donne la commande à lancer après le oui)', { cafe: { type: 'string' }, status: { type: 'string' } }, 'lecture',
  ({ db, args }) => statusPlan(db, required(args.cafe, 'cafe'), required(args.status, 'status') as never, args.env as string));
