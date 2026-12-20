import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { safeNext } from '../../../auth/auth';
import { requireUser } from '../../../auth/guards';
import { getDb } from '../../../db/client';
import { listReviews, myReview, ReviewError, tagCounts, upsertReview } from '../../../domain/reviews';

/**
 * POST formulaire cafeId, body, tags (répétable) (+ next?) : crée ou modifie l'avis du membre.
 * JSON { review, woffees } ou { error } (403 sans visite confirmée, 404, 422) si Accept: application/json ; sinon 303 vers `next?avis=ok|erreur=…`.
 */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  const form = await ctx.request.formData().catch(() => null);
  const cafeId = String(form?.get('cafeId') ?? '');
  if (!cafeId) return new Response('cafeId requis', { status: 400 });
  const json = ctx.request.headers.get('accept')?.includes('application/json');
  const back = new URL(safeNext(String(form?.get('next') ?? ''), '/fr/passport/'), ctx.url);
  try {
    const r = await upsertReview(getDb(env), user.id, { cafeId, body: String(form?.get('body') ?? ''), tags: form?.getAll('tags').map(String) });
    if (json) return Response.json(r);
    back.searchParams.set('avis', 'ok');
  } catch (e) {
    if (!(e instanceof ReviewError)) throw e;
    if (json) return Response.json({ error: e.message }, { status: e.status });
    back.searchParams.set('erreur', e.message);
  }
  return ctx.redirect(back.pathname + back.search, 303);
};

/** GET ?cafeId= → { reviews, tags: [{ tag, count }], mine } (mine : l'avis du membre connecté, tout statut, sinon null). */
export const GET: APIRoute = async (ctx) => {
  const cafeId = ctx.url.searchParams.get('cafeId');
  if (!cafeId) return new Response('cafeId requis', { status: 400 });
  const db = getDb(env);
  const u = ctx.locals.user;
  const [list, tags, mine] = await Promise.all([listReviews(db, cafeId), tagCounts(db, cafeId), u ? myReview(db, u.id, cafeId) : null]);
  return Response.json({ reviews: list, tags, mine: mine ?? null }, { headers: { 'cache-control': 'private, no-store' } });
};
