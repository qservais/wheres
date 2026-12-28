import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { safeNext } from '../../../auth/auth';
import { requireUser } from '../../../auth/guards';
import { getDb } from '../../../db/client';
import { listReviews, myReview, ReviewError, reviewForm, reviewTagLabel, tagCounts, upsertReview } from '../../../domain/reviews';
import { evaluateSecrets } from '../../../domain/secret-stickers';

/**
 * POST formulaire cafeId, body, tags (répétable) (+ next?) : crée ou modifie l'avis du membre.
 * JSON { review, woffees } ou { error } (403 sans visite confirmée, 404, 422) si Accept: application/json ; sinon 303 vers `next?avis=ok|erreur=…`.
 */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  const form = await ctx.request.formData().catch(() => null);
  const cafeId = String(form?.get('cafeId') ?? '');
  if (!cafeId) return new Response('cafeId requis', { status: 400 });
  const json = ctx.request.headers.get('accept')?.includes('application/json');
  const back = new URL(safeNext(String(form?.get('next') ?? ''), '/fr/passport/'), ctx.url);
  try {
    const db = getDb(env);
    const r = await upsertReview(db, user.id, { cafeId, body: String(form?.get('body') ?? ''), tags: form?.getAll('tags').map(String) });
    const secrets = (await evaluateSecrets(db, user.id)).length; // révélation au prochain affichage, jamais les noms ici
    if (json) return Response.json({ ...r, secrets });
    back.searchParams.set('avis', 'ok');
  } catch (e) {
    if (!(e instanceof ReviewError)) throw e;
    if (json) return Response.json({ error: e.message }, { status: e.status });
    back.searchParams.set('erreur', e.message);
  }
  return ctx.redirect(back.pathname + back.search, 303);
};

/** GET ?cafeId= → { signedIn, reviews, tags: [{ tag, count }], mine } (mine : l'avis du membre connecté, tout statut, sinon null ; sans les avis des membres qu'il a bloqués).
 *  Pour l'app : `labels` (nom de chaque étiquette citée) ; `form` (droit d'écrire, longueur, étiquettes à proposer), null sans session. */
export const GET: APIRoute = async (ctx) => {
  const cafeId = ctx.url.searchParams.get('cafeId');
  if (!cafeId) return new Response('cafeId requis', { status: 400 });
  const db = getDb(env);
  const u = ctx.locals.user;
  const [list, tags, mine] = await Promise.all([listReviews(db, cafeId, 50, u?.id), tagCounts(db, cafeId), u ? myReview(db, u.id, cafeId) : null]);
  const form = u ? await reviewForm(db, u.id, cafeId, mine?.tags) : null;
  const labels = Object.fromEntries([...tags.map((t) => t.tag), ...list.flatMap((r) => r.tags)].map((t) => [t, reviewTagLabel(t)]));
  return Response.json({ signedIn: !!u, reviews: list, tags, labels, mine: mine ?? null, form }, { headers: { 'cache-control': 'private, no-store' } });
};
