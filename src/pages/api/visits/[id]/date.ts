import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { safeNext } from '../../../../auth/auth';
import { requireUser } from '../../../../auth/guards';
import { getDb } from '../../../../db/client';
import { InvalidVisitError, NotFoundError, setVisitDate } from '../../../../domain/collection';
import { memberError, wantsJson } from '../../../../lib/member-json';

/** POST (formulaire : visitedOn AAAA-MM-JJ, next?) : corrige le jour d'un passage non confirmé. JSON { visitedOn } ou 422 { error: 'date', message } ; sinon 303 vers `next`, avec `erreur=date` si la date est refusée. */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  const form = await ctx.request.formData().catch(() => null);
  const next = new URL(safeNext(String(form?.get('next') ?? ''), '/fr/passport/journal/'), ctx.url);
  const json = wantsJson(ctx.request), day = String(form?.get('visitedOn') ?? '');
  try {
    await setVisitDate(getDb(env), user.id, ctx.params.id ?? '', day);
  } catch (e) {
    if (e instanceof NotFoundError) return json ? memberError(404, 'not_found') : new Response('Visite introuvable', { status: 404 });
    if (!(e instanceof InvalidVisitError)) throw e;
    if (json) return memberError(422, 'date', { message: 'Date pas changée : elle est dans le futur, ou tu as déjà un passage ce jour-là dans ce café.' });
    next.searchParams.set('erreur', 'date');
  }
  if (json) return Response.json({ visitedOn: day });
  return ctx.redirect(next.pathname + next.search + next.hash, 303);
};
