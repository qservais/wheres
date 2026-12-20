import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { safeNext } from '../../auth/auth';
import { requireUser } from '../../auth/guards';
import { getDb } from '../../db/client';
import { NotFoundError, toggleFavorite } from '../../domain/collection';

/** POST cafeId (+ next) → bascule le favori. JSON si Accept: application/json, sinon 303 vers `next`. */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  const form = await ctx.request.formData().catch(() => null);
  const cafeId = String(form?.get('cafeId') ?? '');
  if (!cafeId) return new Response('cafeId requis', { status: 400 });
  let favorite: boolean;
  try {
    favorite = await toggleFavorite(getDb(env), user.id, cafeId);
  } catch (e) {
    if (e instanceof NotFoundError) return new Response('Café introuvable', { status: 404 });
    throw e;
  }
  if (ctx.request.headers.get('accept')?.includes('application/json')) return Response.json({ favorite });
  return ctx.redirect(safeNext(String(form?.get('next') ?? ''), '/fr/favorites/'), 303);
};
