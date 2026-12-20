import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { safeNext } from '../../../../auth/auth';
import { requireUser } from '../../../../auth/guards';
import { getDb } from '../../../../db/client';
import { deleteVisit, NotFoundError } from '../../../../domain/collection';
import { balance } from '../../../../domain/woffees';

/** POST (formulaire, + next?) : supprime la visite du membre, sa photo, et annule ses woffees. JSON { balance } ou 303 vers `next`. */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  const form = await ctx.request.formData().catch(() => null);
  const db = getDb(env);
  try {
    const { photoR2Key } = await deleteVisit(db, user.id, ctx.params.id ?? '');
    if (photoR2Key) await env.MEDIA.delete(photoR2Key);
  } catch (e) {
    if (e instanceof NotFoundError) return new Response('Visite introuvable', { status: 404 });
    throw e;
  }
  if (ctx.request.headers.get('accept')?.includes('application/json')) return Response.json({ balance: await balance(db, user.id) });
  return ctx.redirect(safeNext(String(form?.get('next') ?? ''), '/fr/passport/'), 303);
};
