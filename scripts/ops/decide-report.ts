import { run, required } from './_cli';
import { OpsError, reviewState } from './ops';
import { OPS_ACTOR } from '../../src/domain/audit';
import { decideReport, ReviewError } from '../../src/domain/reviews';

run('decide-report --env dev|prod --id <review.id> --decision restore|remove\n  remove retire l\'avis et annule ses woffees.',
  { id: { type: 'string' }, decision: { type: 'string' } }, 'confirmer', async ({ db, args }) => {
    try {
      return await decideReport(db, OPS_ACTOR, required(args.id, 'id'), required(args.decision, 'decision') as 'restore');
    } catch (e) {
      throw e instanceof ReviewError ? new OpsError(e.message) : e;
    }
  },
  ({ db, args }) => reviewState(db, required(args.id, 'id')));
