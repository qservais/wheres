import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { getDb } from '../../db/client';
import { NotFoundError } from '../../domain/collection';
import { likeCounts, toggleLike } from '../../domain/likes';
import { clientIp, currentVoter, rateLimiter, tooMany, voterFor } from '../../lib/voter';

const MAX_IDS = 99; // avec le votant : 100 paramètres liés, le plafond de D1
const limited = rateLimiter(30);

/** POST formulaire `cafeId` : interrupteur. → { liked, count }. Le cookie anonyme n'est posé qu'ici, au premier clic. */
export const POST: APIRoute = async (ctx) => {
  if (limited(clientIp(ctx.request))) return tooMany();
  const form = await ctx.request.formData().catch(() => null);
  const cafeId = String(form?.get('cafeId') ?? '');
  if (!cafeId) return new Response('cafeId requis', { status: 400 });

  const { voter, setCookie } = await voterFor(ctx.request, ctx.locals.user);
  try {
    const res = Response.json(await toggleLike(getDb(env), cafeId, voter), { headers: { 'cache-control': 'private, no-store' } });
    if (setCookie) res.headers.append('set-cookie', setCookie);
    return res;
  } catch (e) {
    if (e instanceof NotFoundError) return new Response('Café introuvable', { status: 404 });
    throw e;
  }
};

/** GET ?ids=a,b,c → { counts: { [cafeId]: n }, liked: cafeId[] } (liked : ceux du votant courant). */
export const GET: APIRoute = async (ctx) => {
  const ids = [...new Set((ctx.url.searchParams.get('ids') ?? '').split(',').filter(Boolean))].slice(0, MAX_IDS);
  const voter = await currentVoter(ctx.request, ctx.locals.user);
  return Response.json(await likeCounts(getDb(env), ids, voter), { headers: { 'cache-control': 'private, no-store' } });
};
