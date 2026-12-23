import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { safeNext } from '../../../../auth/auth';
import { requireUser } from '../../../../auth/guards';
import { getDb } from '../../../../db/client';
import { isDrink, NotFoundError, setVisitDrink } from '../../../../domain/collection';

/** POST (formulaire : drink, vide pour effacer ; next?) : ce que le membre a bu lors de sa visite. JSON { drink } ou 303 vers `next`. Aucun woffee. */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  const form = await ctx.request.formData().catch(() => null);
  const raw = String(form?.get('drink') ?? '');
  const drink = raw === '' ? null : isDrink(raw) ? raw : undefined;
  if (drink === undefined) return new Response('Boisson inconnue', { status: 422 });
  try {
    await setVisitDrink(getDb(env), user.id, ctx.params.id ?? '', drink);
  } catch (e) {
    if (e instanceof NotFoundError) return new Response('Visite introuvable', { status: 404 });
    throw e;
  }
  if (ctx.request.headers.get('accept')?.includes('application/json')) return Response.json({ drink });
  return ctx.redirect(safeNext(String(form?.get('next') ?? ''), '/fr/passport/journal/'), 303);
};
