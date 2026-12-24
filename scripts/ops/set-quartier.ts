import { run, required } from './_cli';
import { setQuartier } from './ops';

run('set-quartier --env dev|prod --cafes <id|slug>,<id|slug> --quartier "<nom>" [--new]', { cafes: { type: 'string' }, quartier: { type: 'string' }, new: { type: 'boolean' } },
  async ({ db, args }) => setQuartier(db, required(args.cafes, 'cafes').split(',').map((s) => s.trim()).filter(Boolean), required(args.quartier, 'quartier').trim(), { create: Boolean(args.new) }));
