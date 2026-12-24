import { run, required } from './_cli';
import { editState, OpsError } from './ops';
import { OPS_ACTOR } from '../../src/domain/audit';
import { ClaimError, decideEdit } from '../../src/domain/claims';

run('decide-edit --env dev|prod --edit <id> --status approved|refused [--reason "…"]', { edit: { type: 'string' }, status: { type: 'string' }, reason: { type: 'string' } }, 'confirmer',
  async ({ db, env, args }) => {
    try {
      const r = await decideEdit(db, env.MEDIA, OPS_ACTOR, required(args.edit, 'edit'), required(args.status, 'status') as 'approved', args.reason as string | undefined);
      return { id: r.id, cafeId: r.cafeId, field: r.field, status: r.status };
    } catch (e) {
      throw e instanceof ClaimError ? new OpsError(e.message) : e;
    }
  },
  ({ db, args }) => editState(db, required(args.edit, 'edit')));
