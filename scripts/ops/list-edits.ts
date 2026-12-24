import { run } from './_cli';
import { listEdits, type EditRequest } from '../../src/domain/claims';

run('list-edits --env dev|prod [--status pending|approved|refused]', { status: { type: 'string' } },
  ({ db, args }) => listEdits(db, (args.status as EditRequest['status']) ?? 'pending'), () => true);
