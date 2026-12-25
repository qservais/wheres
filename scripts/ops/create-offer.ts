import { run, required } from './_cli';
import { cafeStates, createOffer } from './ops';

run('create-offer --env dev|prod --cafe <id|slug> --title "…" --cost <woffees> --stock <n> [--description "…"] [--starts 2027-01-01] [--ends 2027-02-01] [--status draft|active|archived]',
  { cafe: { type: 'string' }, title: { type: 'string' }, description: { type: 'string' }, cost: { type: 'string' }, stock: { type: 'string' }, starts: { type: 'string' }, ends: { type: 'string' }, status: { type: 'string' } }, 'confirmer',
  ({ db, args }) => createOffer(db, {
    cafe: required(args.cafe, 'cafe'), title: required(args.title, 'title'), cost: required(args.cost, 'cost'), stock: required(args.stock, 'stock'),
    description: args.description as string | undefined, starts: args.starts as string | undefined, ends: args.ends as string | undefined, status: args.status as string | undefined,
  }),
  ({ db, args }) => cafeStates(db, [required(args.cafe, 'cafe')]));
