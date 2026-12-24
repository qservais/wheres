import { run } from './_cli';
import { listClaims, type Claim } from '../../src/domain/claims';

run('list-claims --env dev|prod [--status pending|verified|refused|disputed|revoked]', { status: { type: 'string' } },
  ({ db, args }) => listClaims(db, (args.status as Claim['status']) ?? 'pending'), () => true);
