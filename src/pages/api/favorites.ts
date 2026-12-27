import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { safeNext } from '../../auth/auth';
import { requireUser } from '../../auth/guards';
import { getDb } from '../../db/client';
import { and, eq, inArray } from 'drizzle-orm';
import { favorites } from '../../db/schema';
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

const MAX_IDS = 99; // avec le membre : 100 paramètres liés, le plafond de D1

/** GET ?ids=a,b → { signedIn, favorites: cafeId[] } : lesquels de ces cafés sont dans « À visiter » du membre courant. Sans session : aucun, sans redirection (les apps natives lisent l'état d'une fiche). */
export const GET: APIRoute = async (ctx) => {
  const headers = { 'cache-control': 'private, no-store' };
  const user = ctx.locals.user;
  const ids = [...new Set((ctx.url.searchParams.get('ids') ?? '').split(',').filter(Boolean))].slice(0, MAX_IDS);
  if (!user || !ids.length) return Response.json({ signedIn: !!user, favorites: [] }, { headers });
  const rows = await getDb(env).select({ id: favorites.cafeId }).from(favorites).where(and(eq(favorites.userId, user.id), inArray(favorites.cafeId, ids)));
  return Response.json({ signedIn: true, favorites: rows.map((r) => r.id) }, { headers });
};
