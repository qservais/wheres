import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { safeNext } from '../../../auth/auth';
import { requireUser } from '../../../auth/guards';
import { getDb } from '../../../db/client';
import { rateLimiter, tooMany } from '../../../lib/voter';
import { markBonUsed, ShopError } from '../../../domain/shop';

const limited = rateLimiter(30);

/** POST formulaire bon (+ next?) : le membre déclare utilisé son bon à code comptoir → JSON { id, usedAt } ou { error } (403/404/409) ; sinon 303 vers `next`, avec `?erreur=…` s'il est refusé. */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  if (limited(user.id)) return tooMany();
  const form = await ctx.request.formData().catch(() => null);
  const bon = String(form?.get('bon') ?? '');
  if (!bon) return new Response('bon requis', { status: 400 });
  const json = ctx.request.headers.get('accept')?.includes('application/json');
  const back = new URL(safeNext(String(form?.get('next') ?? ''), '/fr/passport/portefeuille/'), ctx.url);
  try {
    const r = await markBonUsed(getDb(env), user.id, bon);
    if (json) return Response.json(r);
  } catch (e) {
    if (!(e instanceof ShopError)) throw e;
    if (json) return Response.json({ error: e.message }, { status: e.status });
    back.searchParams.set('erreur', e.message);
  }
  return ctx.redirect(back.pathname + back.search + back.hash, 303);
};
