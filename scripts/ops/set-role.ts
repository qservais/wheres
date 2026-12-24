import { run, required } from './_cli';
import { memberState, setRole } from './ops';

run('set-role --env dev|prod --email <email> --role user|editor|admin', { email: { type: 'string' }, role: { type: 'string' } }, 'confirmer',
  async ({ db, args }) => { await setRole(db, required(args.email, 'email'), required(args.role, 'role') as never); return { email: args.email, role: args.role }; },
  ({ db, args }) => memberState(db, required(args.email, 'email')));
