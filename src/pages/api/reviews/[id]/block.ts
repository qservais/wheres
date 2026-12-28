import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { safeNext } from '../../../../auth/auth';
import { requireUser } from '../../../../auth/guards';
import { getDb } from '../../../../db/client';
import { blockAuthor, ReviewError } from '../../../../domain/reviews';
import { memberError, wantsJson } from '../../../../lib/member-json';

/** POST (formulaire next?), membre connecté : bloque l'auteur de l'avis et signale l'avis. JSON { blocked: true } ou 303 vers `next?bloque=1` ; 404, 422 (son propre avis). */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  const form = await ctx.request.formData().catch(() => null);
  try {
    const r = await blockAuthor(getDb(env), user.id, ctx.params.id ?? '');
    if (ctx.request.headers.get('accept')?.includes('application/json')) return Response.json(r, { headers: { 'cache-control': 'private, no-store' } });
  } catch (e) {
    if (e instanceof ReviewError) return wantsJson(ctx.request) ? memberError(e.status, e.message) : new Response(e.message, { status: e.status });
    throw e;
  }
  const back = new URL(safeNext(String(form?.get('next') ?? ''), '/fr/'), ctx.url);
  back.searchParams.set('bloque', '1');
  return ctx.redirect(back.pathname + back.search, 303);
};
