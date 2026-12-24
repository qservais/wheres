import { run, required } from './_cli';
import { excludeMember, memberState } from './ops';

run('exclude-member --env dev|prod --member <e-mail ou user.id> --reason <raison interne>\n  Compte abusif : retire tous ses avis et supprime le compte (données et photos comprises). Irréversible.',
  { member: { type: 'string' }, reason: { type: 'string' } }, 'confirmer',
  ({ db, env, args }) => excludeMember(db, env.MEDIA, required(args.member, 'member'), required(args.reason, 'reason')),
  ({ db, args }) => memberState(db, required(args.member, 'member')));
