import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { safeNext } from '../../auth/auth';
import { requireUser } from '../../auth/guards';
import { getDb } from '../../db/client';
import { PROOF_TYPE } from '../../db/schema';
import { ClaimError, createClaim, opsMail, storeClaimProof } from '../../domain/claims';
import { sniffPhoto } from '../../domain/collection';
import { listedCafe } from '../../domain/contributions';
import { claimView } from '../../domain/owner';
import { sendMail } from '../../lib/email';
import { memberError, memberJson, noCafe, wantsJson } from '../../lib/member-json';

const PDF = (b: Uint8Array) => b[0] === 0x25 && b[1] === 0x50 && b[2] === 0x44 && b[3] === 0x46;

/** GET ?cafeId= : ma demande sur cette fiche, pour l'app. 404 si le café n'est pas visible. */
export const GET: APIRoute = async (ctx) => {
  const id = ctx.url.searchParams.get('cafeId');
  if (!id) return noCafe();
  const cafe = await listedCafe(getDb(env), id);
  return cafe ? memberJson(ctx.locals.user, (db, me) => claimView(db, me, cafe)) : memberError(404, 'not_found');
};

/** POST multipart : cafeId, role, proEmail, proofType, proofRef?, document? (PDF ou image, 8 Mo), next. 303 vers `next?demande=…` ; JSON : { claim } ou { error }. */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  const form = await ctx.request.formData().catch(() => null);
  if (!form) return new Response('Formulaire invalide', { status: 400 });
  const next = safeNext(String(form.get('next') ?? ''), '/fr/proprietaire/');
  const back = (q: Record<string, string>) => {
    const u = new URL(next, ctx.url);
    for (const [k, v] of Object.entries(q)) u.searchParams.set(k, v);
    return ctx.redirect(u.pathname + u.search, 303);
  };

  const proofType = String(form.get('proofType') ?? '') as (typeof PROOF_TYPE)[number];
  let proofRef: string | null = String(form.get('proofRef') ?? '') || null;
  const db = getDb(env);
  let key: string | null = null;
  try {
    if (proofType === 'document') {
      const doc = form.get('document');
      const head = doc instanceof File && doc.size > 0 && doc.size <= 8 * 1024 * 1024 ? new Uint8Array(await doc.slice(0, 4).arrayBuffer()) : null;
      const type = !head ? null : PDF(head) ? 'application/pdf' : await sniffPhoto(doc as File);
      if (!type) throw new ClaimError(422, 'Joins un justificatif : PDF ou photo, 8 Mo maximum.');
      key = await storeClaimProof(env.MEDIA, user.id, doc as File, type);
      proofRef = key;
    } else if (proofType === 'phone_callback' && !proofRef) {
      throw new ClaimError(422, 'Donne-nous le numéro professionnel où te rappeler.');
    }
    const claim = await createClaim(db, user.id, String(form.get('cafeId') ?? ''), { role: String(form.get('role') ?? ''), proEmail: String(form.get('proEmail') ?? ''), proofType, proofRef });
    await sendMail(opsMail(`Revendication ${claim.id}`, [
      `Nouvelle revendication ${claim.id}`, `Café : ${claim.cafeId}`, `Compte : ${user.email}`, `Rôle : ${claim.role}`,
      `E-mail pro : ${claim.proEmail}`, `Preuve : ${claim.proofType}${claim.proofRef ? ` (${claim.proofRef})` : ''}`,
    ])).catch((e) => console.error('[claims] notification', e));
    return wantsJson(ctx.request) ? Response.json({ claim: { id: claim.id, status: claim.status, challengeToken: claim.challengeToken } }, { status: 201 }) : back({ demande: claim.id });
  } catch (e) {
    if (key) await env.MEDIA.delete(key);
    if (e instanceof ClaimError) return wantsJson(ctx.request) ? memberError(e.status, e.message) : back({ erreur: e.message });
    throw e;
  }
};
