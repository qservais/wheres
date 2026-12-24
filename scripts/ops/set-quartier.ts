import { run, required } from './_cli';
import { cafeStates, setQuartier } from './ops';

run('set-quartier --env dev|prod --cafes <id|slug>,<id|slug> --quartier "<nom>" [--new]', { cafes: { type: 'string' }, quartier: { type: 'string' }, new: { type: 'boolean' } }, 'confirmer',
  async ({ db, args }) => setQuartier(db, required(args.cafes, 'cafes').split(',').map((s) => s.trim()).filter(Boolean), required(args.quartier, 'quartier').trim(), { create: Boolean(args.new) }),
  ({ db, args }) => cafeStates(db, required(args.cafes, 'cafes').split(',').map((s) => s.trim()).filter(Boolean)));
