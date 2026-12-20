import { env } from 'cloudflare:workers';
import { beforeEach, describe, expect, it } from 'vitest';
import { eq } from 'drizzle-orm';
import { requireCafeManager } from '../../src/auth/guards';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { OPS_ACTOR } from '../../src/domain/audit';
import { checkDomainChallenge, createClaim, decideClaim, isClaimed, PROOF_RETENTION_MS, purgeClaimProofs } from '../../src/domain/claims';
import { POST as postClaim } from '../../src/pages/api/claims';
import { apiCtx, seedUser, seedWorld } from '../helpers/fixtures';

const PDF = new Uint8Array([0x25, 0x50, 0x44, 0x46, 0x2d, 0x31, 0x2e, 0x34, 10]);
const input = { role: 'Propriétaire', proEmail: 'patron@cafe.be', proofType: 'phone_callback' as const, proofRef: '+32 4 123 45 67' };
const managerCtx = (id: string) => apiCtx(new Request('https://wheres.coffee/fr/proprietaire/'), { id, role: 'user' });
const isManager = (id: string, cafe: string) => requireCafeManager(managerCtx(id), cafe).then(() => true, () => false);

let db: Db;
beforeEach(async () => {
  await reset();
  db = await seedWorld(2);
  await seedUser(db, 'u1');
  await seedUser(db, 'u2');
});

describe('revendication', () => {
  it('une seconde demande pending du même utilisateur sur le même café → 409', async () => {
    await createClaim(db, 'u1', 'k1', input);
    await expect(createClaim(db, 'u1', 'k1', input)).rejects.toMatchObject({ status: 409 });
    await createClaim(db, 'u1', 'k2', input); // autre café : OK
    await createClaim(db, 'u2', 'k1', input); // autre utilisateur : OK
  });

  it('domain_challenge génère un jeton ; les autres preuves non', async () => {
    const a = await createClaim(db, 'u1', 'k1', { ...input, proofType: 'domain_challenge' });
    const b = await createClaim(db, 'u2', 'k1', input);
    expect(a.challengeToken).toMatch(/^wc-/);
    expect(b.challengeToken).toBeNull();
  });

  it('deux utilisateurs différents peuvent être vérifiés (multi-gestionnaires)', async () => {
    const a = await createClaim(db, 'u1', 'k1', input);
    const b = await createClaim(db, 'u2', 'k1', input);
    await decideClaim(db, OPS_ACTOR, a.id, 'verified');
    await decideClaim(db, OPS_ACTOR, b.id, 'verified');
    expect(await isManager('u1', 'k1')).toBe(true);
    expect(await isManager('u2', 'k1')).toBe(true);
    expect(await isClaimed(db, 'k1')).toBe(true);
    const log = await db.select().from(s.auditLog).where(eq(s.auditLog.action, 'claim.verified'));
    expect(log).toHaveLength(2);
    expect(log.every((l) => l.actorId === 'claude-ops')).toBe(true);
  });

  it('revoked retire l’accès immédiatement', async () => {
    const a = await createClaim(db, 'u1', 'k1', input);
    await decideClaim(db, OPS_ACTOR, a.id, 'verified');
    expect(await isManager('u1', 'k1')).toBe(true);
    await decideClaim(db, OPS_ACTOR, a.id, 'revoked', 'Ne travaille plus au café');
    expect(await isManager('u1', 'k1')).toBe(false);
    expect(await isClaimed(db, 'k1')).toBe(false);
  });

  it('refused exige une raison', async () => {
    const a = await createClaim(db, 'u1', 'k1', input);
    await expect(decideClaim(db, OPS_ACTOR, a.id, 'refused')).rejects.toMatchObject({ status: 422 });
    await expect(decideClaim(db, OPS_ACTOR, a.id, 'refused', '  ')).rejects.toMatchObject({ status: 422 });
    const r = await decideClaim(db, OPS_ACTOR, a.id, 'refused', 'Aucun lien établi');
    expect(r).toMatchObject({ status: 'refused', reason: 'Aucun lien établi' });
    expect(await isManager('u1', 'k1')).toBe(false);
  });

  it('une connexion Google seule ne crée aucun droit (Review Focus 3 : pas de revendication par simple connexion)', async () => {
    const now = new Date();
    await db.insert(s.account).values({ id: 'acc-g', accountId: 'google-sub-1', providerId: 'google', userId: 'u1', createdAt: now, updatedAt: now });
    expect(await isManager('u1', 'k1')).toBe(false);
    // Même avec une demande déposée (adresse pro = adresse Google), tant que personne n'a décidé : aucun droit.
    const res = await postClaim(apiCtx(form({ cafeId: 'k1', role: 'Propriétaire', proEmail: 'u1@example.com', proofType: 'domain_challenge', next: '/fr/x/' }), { id: 'u1', email: 'u1@example.com' }));
    expect(res.status).toBe(303);
    expect(await isManager('u1', 'k1')).toBe(false);
    expect(await isClaimed(db, 'k1')).toBe(false);
    expect(await db.select().from(s.businessManagers)).toHaveLength(0);
    // Le formulaire ne peut pas s'auto-attribuer un statut.
    await postClaim(apiCtx(form({ cafeId: 'k2', role: 'x', proEmail: 'u1@example.com', proofType: 'phone_callback', proofRef: '+3241234567', status: 'verified', next: '/fr/x/' }), { id: 'u1', email: 'u1@example.com' }));
    expect((await db.select().from(s.businessClaims)).every((c) => c.status === 'pending')).toBe(true);
    expect(await isManager('u1', 'k2')).toBe(false);
  });

  it('anonyme → redirection vers la connexion, rien n’est écrit', async () => {
    await expect(postClaim(apiCtx(form({ cafeId: 'k1', role: 'x', proEmail: 'a@b.be', proofType: 'phone_callback', proofRef: '1234567' }), null))).rejects.toMatchObject({ response: { status: 303 } });
    expect(await db.select().from(s.businessClaims)).toHaveLength(0);
  });

  it('justificatif document stocké en R2 claims/, référence purgée 90 jours après la décision (cron)', async () => {
    const res = await postClaim(apiCtx(form({ cafeId: 'k1', role: 'Gérante', proEmail: 'g@cafe.be', proofType: 'document', document: new File([PDF], 'bce.pdf'), next: '/fr/x/' }), { id: 'u1', email: 'u1@example.com' }));
    expect(res.status).toBe(303);
    expect(res.headers.get('location')).toMatch(/demande=/);
    const [claim] = await db.select().from(s.businessClaims);
    expect(claim.proofRef).toMatch(/^claims\/u1\//);
    expect(await env.MEDIA.head(claim.proofRef!)).not.toBeNull();

    const decided = await decideClaim(db, OPS_ACTOR, claim.id, 'verified');
    const t = decided.decidedAt!.getTime();
    expect(await purgeClaimProofs(db, env.MEDIA, new Date(t + PROOF_RETENTION_MS - 86_400_000))).toBe(0);
    expect(await env.MEDIA.head(claim.proofRef!)).not.toBeNull();
    expect(await purgeClaimProofs(db, env.MEDIA, new Date(t + PROOF_RETENTION_MS + 1000))).toBe(1);
    expect(await env.MEDIA.head(claim.proofRef!)).toBeNull();
    expect((await db.select().from(s.businessClaims))[0].proofRef).toBeNull();
  });

  it('un justificatif qui n’est ni PDF ni image est refusé, sans écriture', async () => {
    const res = await postClaim(apiCtx(form({ cafeId: 'k1', role: 'x', proEmail: 'g@cafe.be', proofType: 'document', document: new File(['<html>'], 'x.pdf'), next: '/fr/x/' }), { id: 'u1', email: 'u1@example.com' }));
    expect(res.headers.get('location')).toMatch(/erreur=/);
    expect(await db.select().from(s.businessClaims)).toHaveLength(0);
    expect((await env.MEDIA.list({ prefix: 'claims/' })).objects).toHaveLength(0);
  });

  it('checkDomainChallenge : TXT DNS ou fichier .well-known sur le domaine officiel', async () => {
    const claim = { challengeToken: 'wc-abc' };
    const calls: string[] = [];
    const fake = (txt: string, file: string) => (async (u: string) => {
      calls.push(String(u));
      if (String(u).startsWith('https://cloudflare-dns.com/')) return Response.json({ Answer: txt ? [{ data: `"${txt}"` }] : [] });
      return new Response(file, { status: file ? 200 : 404 });
    }) as unknown as typeof fetch;
    expect(await checkDomainChallenge(claim, 'https://www.cafe.be/menu', fake('wc-abc', ''))).toBe(true);
    expect(calls[0]).toContain('name=_wheres-coffee.cafe.be');
    expect(await checkDomainChallenge(claim, 'cafe.be', fake('', 'wc-abc\n'))).toBe(true);
    expect(await checkDomainChallenge(claim, 'cafe.be', fake('wc-autre', 'rien'))).toBe(false);
    expect(await checkDomainChallenge(claim, null, fake('wc-abc', 'wc-abc'))).toBe(false);
  });
});

function form(fields: Record<string, string | File>) {
  const fd = new FormData();
  for (const [k, v] of Object.entries(fields)) fd.set(k, v);
  return new Request('https://wheres.coffee/api/claims/', { method: 'POST', body: fd });
}

/** Le stockage persiste d'un test à l'autre dans un fichier : on repart de zéro. */
async function reset() {
  await env.DB.exec('PRAGMA foreign_keys = OFF');
  for (const t of ['business_claims', 'business_managers', 'edit_requests', 'audit_log', 'opening_hours', 'opening_exceptions', 'cafe_media', 'account', 'visits', 'favorites', 'field_sources', 'collection_items', 'cafes']) {
    await env.DB.prepare(`DELETE FROM ${t}`).run().catch(() => {});
  }
  const objs = await env.MEDIA.list();
  if (objs.objects.length) await env.MEDIA.delete(objs.objects.map((o) => o.key));
}
