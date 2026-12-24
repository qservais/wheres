import { run, required } from './_cli';
import { offerState, updateOffer } from './ops';

run('update-offer --env dev|prod --offer <id> [--title "…"] [--description "…"] [--status draft|active|archived]',
  { offer: { type: 'string' }, title: { type: 'string' }, description: { type: 'string' }, status: { type: 'string' } }, 'confirmer',
  ({ db, args }) => updateOffer(db, required(args.offer, 'offer'), { title: args.title as string | undefined, description: args.description as string | undefined, status: args.status as string | undefined }),
  ({ db, args }) => offerState(db, required(args.offer, 'offer')));
