import { eq } from 'drizzle-orm';
import { run, required } from './_cli';
import { claimState, OpsError } from './ops';
import { businessClaims, cafes } from '../../src/db/schema';
import { OPS_ACTOR } from '../../src/domain/audit';
import { checkDomainChallenge, ClaimError, decideClaim } from '../../src/domain/claims';

const usage = 'decide-claim --env dev|prod --claim <id> --status verified|refused|disputed|revoked [--reason "…"] [--force]\n'
  + '  verified sur une preuve domain_challenge vérifie d\'abord le jeton (DNS TXT ou fichier .well-known) ; --force pour passer outre.';

run(usage, { claim: { type: 'string' }, status: { type: 'string' }, reason: { type: 'string' }, force: { type: 'boolean' } }, 'confirmer', async ({ db, args }) => {
  const id = required(args.claim, 'claim');
  const status = required(args.status, 'status') as 'verified';
  const claim = await db.select().from(businessClaims).where(eq(businessClaims.id, id)).get();
  if (!claim) throw new OpsError(`Revendication introuvable : ${id}`);
  if (status === 'verified' && claim.proofType === 'domain_challenge' && !args.force) {
    const cafe = await db.select({ website: cafes.website }).from(cafes).where(eq(cafes.id, claim.cafeId)).get();
    if (!(await checkDomainChallenge(claim, cafe?.website ?? null))) throw new OpsError('Jeton introuvable sur le domaine officiel (relancer avec --force si vérifié autrement).');
  }
  try {
    const c = await decideClaim(db, OPS_ACTOR, id, status, args.reason as string | undefined);
    return { id: c.id, cafeId: c.cafeId, status: c.status, reason: c.reason };
  } catch (e) {
    throw e instanceof ClaimError ? new OpsError(e.message) : e;
  }
},
  ({ db, args }) => claimState(db, required(args.claim, 'claim')));
