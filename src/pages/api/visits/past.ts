import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { safeNext } from '../../../auth/auth';
import { requireUser } from '../../../auth/guards';
import { getDb } from '../../../db/client';
import { addPastVisits, InvalidVisitError, NotFoundError, PAST_VISITS_MAX, type PastVisitInput } from '../../../domain/collection';
import { newStickersView } from '../../../domain/me';
import { rateLimiter, tooMany } from '../../../lib/voter';

const limited = rateLimiter(20);

/**
 * Visites passées (souvenirs). Deux formes :
 * - JSON `{ cle?, items: [{ cafeId, visitedOn? }] }` (visitedOn : 'AAAA-MM-JJ', 'AAAA-MM', absent = date inconnue ; cle : même envoi, même clé, compté une fois) ;
 * - formulaire : `cafeId` répété, `when-<cafeId>` = 'AAAA-MM' ou vide (date inconnue), `next?`.
 * Réponse JSON (Accept: application/json) : { added, woffees, newBadges, stickers, completedCities } (stickers : les mêmes que newBadges, nommés et dessinés),
 * sinon 303 vers `next?souvenirs=…&woffees=…&timbres=…&ville=…`.
 */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  if (limited(user.id)) return tooMany();
  const isJson = ctx.request.headers.get('content-type')?.includes('application/json');

  let items: PastVisitInput[];
  let next = '';
  let key: string | undefined;
  if (isJson) {
    const body = (await ctx.request.json().catch(() => null)) as { items?: unknown; cle?: unknown } | null;
    if (!Array.isArray(body?.items)) return new Response('JSON invalide', { status: 400 });
    if (body.cle != null) {
      if (typeof body.cle !== 'string' || !/^[\w-]{8,64}$/.test(body.cle)) return new Response('Clé d’envoi invalide', { status: 422 });
      key = body.cle;
    }
    items = body.items.map((i) => ({ cafeId: String(i?.cafeId ?? ''), visitedOn: i?.visitedOn ? String(i.visitedOn) : null }));
  } else {
    const form = await ctx.request.formData().catch(() => null);
    if (!form) return new Response('Formulaire invalide', { status: 400 });
    items = form.getAll('cafeId').map(String).map((cafeId) => ({ cafeId, visitedOn: String(form.get(`when-${cafeId}`) ?? '') || null }));
    next = String(form.get('next') ?? '');
  }
  if (!items.length || items.some((i) => !i.cafeId)) return new Response('Aucun café choisi', { status: 422 });
  if (items.length > PAST_VISITS_MAX) return new Response(`${PAST_VISITS_MAX} cafés au plus par envoi`, { status: 422 });

  let r;
  try {
    r = await addPastVisits(getDb(env), user.id, items, new Date(), key);
  } catch (e) {
    if (e instanceof NotFoundError) return new Response('Café introuvable', { status: 404 });
    if (e instanceof InvalidVisitError) return new Response('Date invalide : ni dans le futur, ni avant 2000.', { status: 422 });
    throw e;
  }

  if (ctx.request.headers.get('accept')?.includes('application/json')) {
    return Response.json({ added: r.added.length, woffees: r.woffees, newBadges: r.newBadges, stickers: await newStickersView(getDb(env), user.id, r.newBadges), completedCities: r.completedCities });
  }
  const to = new URL(safeNext(next, '/fr/passport/'), ctx.url);
  to.searchParams.set('souvenirs', String(r.added.length));
  to.searchParams.set('woffees', String(r.woffees));
  if (r.newBadges.length) to.searchParams.set('timbres', r.newBadges.join(','));
  if (r.completedCities.length) to.searchParams.set('ville', r.completedCities.join(','));
  return ctx.redirect(to.pathname + to.search, 303);
};
