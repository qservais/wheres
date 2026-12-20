import { run, required } from './_cli';
import { confirmPlace } from './ops';

run('confirm-place --env dev|prod --cafe <id|slug> --place <placeId>', { cafe: { type: 'string' }, place: { type: 'string' } },
  async ({ db, args }) => { await confirmPlace(db, required(args.cafe, 'cafe'), required(args.place, 'place')); return { confirmed: args.place }; });
