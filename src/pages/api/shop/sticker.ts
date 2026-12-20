import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { safeNext } from '../../../auth/auth';
import { requireUser } from '../../../auth/guards';
import { getDb } from '../../../db/client';
import { buySticker, ShopError } from '../../../domain/shop';
import { rateLimiter, tooMany } from '../../../lib/voter';

const limited = rateLimiter(10);

/** POST formulaire stickerId (+ next?) → JSON { stickerId, price, balance } ou { error } (404/409/422) ; sinon 303 vers `next?sticker=<id>|erreur=…`. */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  if (limited(`u:${user.id}`)) return tooMany();
  const form = await ctx.request.formData().catch(() => null);
  const stickerId = String(form?.get('stickerId') ?? '');
  if (!stickerId) return new Response('stickerId requis', { status: 400 });
  const json = ctx.request.headers.get('accept')?.includes('application/json');
  const back = new URL(safeNext(String(form?.get('next') ?? ''), '/fr/boutique/'), ctx.url);
  try {
    const r = await buySticker(getDb(env), user.id, stickerId);
    if (json) return Response.json(r);
    back.searchParams.set('sticker', r.stickerId);
  } catch (e) {
    if (!(e instanceof ShopError)) throw e;
    if (json) return Response.json({ error: e.message }, { status: e.status });
    back.searchParams.set('erreur', e.message);
  }
  return ctx.redirect(back.pathname + back.search, 303);
};
