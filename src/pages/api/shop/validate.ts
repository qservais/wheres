import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { safeNext } from '../../../auth/auth';
import { requireUser } from '../../../auth/guards';
import { getDb } from '../../../db/client';
import { rateLimiter, tooMany } from '../../../lib/voter';
import { ShopError, validateCode } from '../../../domain/shop';

const limited = rateLimiter(30);

/** POST formulaire code (+ next?), réservé au gérant du café de l'offre → JSON { id, title, cafeId, usedAt } ou { error } (403/404/409) ; sinon 303 vers `next?valide=…|erreur=…`. */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  if (limited(user.id)) return tooMany();
  const form = await ctx.request.formData().catch(() => null);
  const code = String(form?.get('code') ?? '');
  if (!code) return new Response('code requis', { status: 400 });
  const json = ctx.request.headers.get('accept')?.includes('application/json');
  const back = new URL(safeNext(String(form?.get('next') ?? ''), '/fr/proprietaire/'), ctx.url);
  try {
    const r = await validateCode(getDb(env), user.id, code);
    if (json) return Response.json(r);
    back.searchParams.set('valide', r.title);
  } catch (e) {
    if (!(e instanceof ShopError)) throw e;
    if (json) return Response.json({ error: e.message }, { status: e.status });
    back.searchParams.set('erreur', e.message);
  }
  return ctx.redirect(back.pathname + back.search, 303);
};
