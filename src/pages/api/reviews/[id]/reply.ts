import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { safeNext } from '../../../../auth/auth';
import { requireUser } from '../../../../auth/guards';
import { getDb } from '../../../../db/client';
import { replyAsManager, ReviewError } from '../../../../domain/reviews';

/** POST formulaire body (+ next?), réservé au gérant actif du café → JSON { reviewId, cafeId, body, createdAt, … } ou { error } (403/404/409/422) ; sinon 303 vers `next?reponse=ok|erreur=…`. */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  const form = await ctx.request.formData().catch(() => null);
  const json = ctx.request.headers.get('accept')?.includes('application/json');
  const back = new URL(safeNext(String(form?.get('next') ?? ''), '/fr/proprietaire/'), ctx.url);
  try {
    const r = await replyAsManager(getDb(env), user.id, ctx.params.id ?? '', String(form?.get('body') ?? ''));
    if (json) return Response.json(r);
    back.searchParams.set('reponse', 'ok');
  } catch (e) {
    if (!(e instanceof ReviewError)) throw e;
    if (json) return Response.json({ error: e.message }, { status: e.status });
    back.searchParams.set('erreur', e.message);
  }
  return ctx.redirect(back.pathname + back.search, 303);
};
