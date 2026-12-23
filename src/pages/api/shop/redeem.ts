import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { safeNext } from '../../../auth/auth';
import { requireUser } from '../../../auth/guards';
import { getDb } from '../../../db/client';
import { rateLimiter, tooMany } from '../../../lib/voter';
import { redeem, ShopError } from '../../../domain/shop';

const limited = rateLimiter(10);

/** POST formulaire offerId (+ key?, next?) → JSON { id, code, balance, sticker } ou { error } (404/409/422) ; sinon 303 vers `next?echange=<id>|erreur=…`. */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  if (limited(user.id)) return tooMany();
  const form = await ctx.request.formData().catch(() => null);
  const offerId = String(form?.get('offerId') ?? '');
  if (!offerId) return new Response('offerId requis', { status: 400 });
  const json = ctx.request.headers.get('accept')?.includes('application/json');
  const back = new URL(safeNext(String(form?.get('next') ?? ''), '/fr/boutique/'), ctx.url);
  try {
    const r = await redeem(getDb(env), user.id, offerId, new Date(), String(form?.get('key') ?? ''));
    if (json) return Response.json(r);
    back.searchParams.set('echange', r.id); // pas le code dans l'URL (historique, journaux)
  } catch (e) {
    if (!(e instanceof ShopError)) throw e;
    if (json) return Response.json({ error: e.message }, { status: e.status });
    back.searchParams.set('erreur', e.message);
  }
  return ctx.redirect(back.pathname + back.search, 303);
};
