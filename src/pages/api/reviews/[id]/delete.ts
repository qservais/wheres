import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { safeNext } from '../../../../auth/auth';
import { requireUser } from '../../../../auth/guards';
import { getDb } from '../../../../db/client';
import { deleteReview, ReviewError } from '../../../../domain/reviews';
import { balance } from '../../../../domain/woffees';
import { memberError, wantsJson } from '../../../../lib/member-json';

/** POST (formulaire, + next?) : supprime l'avis du membre et annule ses woffees. JSON { balance } ou 303 vers `next` ; 404 si ce n'est pas le sien. */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  const form = await ctx.request.formData().catch(() => null);
  const db = getDb(env);
  try {
    await deleteReview(db, user.id, ctx.params.id ?? '');
  } catch (e) {
    if (e instanceof ReviewError) return wantsJson(ctx.request) ? memberError(e.status, e.message) : new Response(e.message, { status: e.status });
    throw e;
  }
  if (ctx.request.headers.get('accept')?.includes('application/json')) return Response.json({ balance: await balance(db, user.id) });
  return ctx.redirect(safeNext(String(form?.get('next') ?? ''), '/fr/passport/'), 303);
};
