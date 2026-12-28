import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { safeNext } from '../../../../auth/auth';
import { requireUser } from '../../../../auth/guards';
import { getDb } from '../../../../db/client';
import { reportReview, ReviewError } from '../../../../domain/reviews';
import { clientIp, rateLimiter, tooMany, voterFor } from '../../../../lib/voter';
import { memberError, wantsJson } from '../../../../lib/member-json';

const limited = rateLimiter(10);

/** POST (formulaire reason?, next?), ouvert à tous, 10/min par IP : le signalement d'un membre masque l'avis, celui d'un visiteur sans compte part seulement en file ops. JSON { reported: true } ou 303 vers `next?signale=1` ; 404, 429. */
export const POST: APIRoute = async (ctx) => {
  if (limited(clientIp(ctx.request))) return tooMany();
  // Session illisible : le signalement d'un membre passerait pour celui d'un visiteur, qui ne masque rien.
  if (ctx.locals.authDown && wantsJson(ctx.request)) requireUser(ctx);
  const form = await ctx.request.formData().catch(() => null);
  const { voter, setCookie } = await voterFor(ctx.request, ctx.locals.user);
  let res: Response;
  try {
    const r = await reportReview(getDb(env), ctx.params.id ?? '', voter, String(form?.get('reason') ?? ''));
    if (ctx.request.headers.get('accept')?.includes('application/json')) res = Response.json(r, { headers: { 'cache-control': 'private, no-store' } });
    else {
      const back = new URL(safeNext(String(form?.get('next') ?? ''), '/fr/'), ctx.url);
      back.searchParams.set('signale', '1');
      res = ctx.redirect(back.pathname + back.search, 303);
    }
  } catch (e) {
    if (e instanceof ReviewError) return wantsJson(ctx.request) ? memberError(e.status, e.message) : new Response(e.message, { status: e.status });
    throw e;
  }
  if (setCookie) res.headers.append('set-cookie', setCookie);
  return res;
};
