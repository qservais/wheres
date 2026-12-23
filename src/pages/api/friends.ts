import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { safeNext } from '../../auth/auth';
import { requireUser } from '../../auth/guards';
import { getDb } from '../../db/client';
import { acceptFriend, blockRequester, dropFriend, FriendError, requestFriend } from '../../domain/friends';

/**
 * POST formulaire : action = request (handle) | accept | drop | block (id d'une ligne où le membre est partie prenante), next?.
 * `request` répond pareil que le pseudo existe ou non. `drop` annule sa demande, refuse celle d'un autre ou retire un ami.
 * JSON { ok: <code>, id? } ou { error: <code>, message } (404/422) si Accept: application/json ; sinon 303 vers `next?ami=<code>&id=…`.
 */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  const form = await ctx.request.formData().catch(() => null);
  if (!form) return new Response('Formulaire invalide', { status: 400 });
  const action = String(form.get('action') ?? '');
  let id = String(form.get('id') ?? '');
  const json = ctx.request.headers.get('accept')?.includes('application/json');
  const back = new URL(safeNext(String(form.get('next') ?? ''), '/fr/profil/amis/'), ctx.url);
  const db = getDb(env);
  let ok: string;
  try {
    if (action === 'request') {
      const r = await requestFriend(db, user.id, String(form.get('handle') ?? ''));
      ok = r.friends ? 'amis' : 'envoyee';
      id = r.id;
    } else if (action === 'accept') {
      await acceptFriend(db, user.id, id);
      ok = 'amis';
    } else if (action === 'drop') {
      ok = await dropFriend(db, user.id, id);
      id = '';
    } else if (action === 'block') {
      await blockRequester(db, user.id, id);
      ok = 'bloque';
      id = '';
    } else return new Response('Action inconnue', { status: 400 });
  } catch (e) {
    if (!(e instanceof FriendError)) throw e;
    if (json) return Response.json({ error: e.code, message: e.message }, { status: e.code === 'introuvable' ? 404 : 422, headers: { 'cache-control': 'private, no-store' } });
    back.searchParams.set('ami', e.code);
    return ctx.redirect(back.pathname + back.search, 303);
  }
  if (json) return Response.json({ ok, id: id || undefined }, { headers: { 'cache-control': 'private, no-store' } });
  back.searchParams.set('ami', ok);
  if (id) back.searchParams.set('id', id);
  return ctx.redirect(back.pathname + back.search, 303);
};
