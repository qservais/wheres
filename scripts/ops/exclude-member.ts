import { run, required } from './_cli';
import { excludeMember } from './ops';

run('exclude-member --env dev|prod --member <e-mail ou user.id> --reason <raison interne>\n  Compte abusif : retire tous ses avis et supprime le compte (données et photos comprises). Irréversible.',
  { member: { type: 'string' }, reason: { type: 'string' } },
  ({ db, env, args }) => excludeMember(db, env.MEDIA, required(args.member, 'member'), required(args.reason, 'reason')));
