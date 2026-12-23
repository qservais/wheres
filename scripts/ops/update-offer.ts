import { run, required } from './_cli';
import { updateOfferText } from './ops';

run('update-offer --env dev|prod --offer <id> [--title "…"] [--description "…"]',
  { offer: { type: 'string' }, title: { type: 'string' }, description: { type: 'string' } },
  ({ db, args }) => updateOfferText(db, required(args.offer, 'offer'), { title: args.title as string | undefined, description: args.description as string | undefined }));
