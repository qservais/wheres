import { run } from './_cli';
import { listOffers } from './ops';

run('list-offers --env dev|prod [--status draft|active|archived]', { status: { type: 'string' } },
  ({ db, args }) => listOffers(db, args.status as string | undefined), () => true);
