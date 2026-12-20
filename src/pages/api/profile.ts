import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { safeNext } from '../../auth/auth';
import { requireUser } from '../../auth/guards';
import { getDb } from '../../db/client';
import { ProfileError, updateProfile } from '../../domain/leaderboard';

/**
 * POST formulaire : handle? (vide = effacer), profilePublic? ('on'|'true'|'1' = public, autre valeur = privé, absent = inchangé : mettre un champ caché profilePublic=off avant la case à cocher), next?.
 * JSON { handle, profilePublic } (ou { error } 409/422) si Accept: application/json, sinon 303 vers `next?ok=1|erreur=…`.
 */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  const form = await ctx.request.formData().catch(() => null);
  if (!form) return new Response('Formulaire invalide', { status: 400 });
  const json = ctx.request.headers.get('accept')?.includes('application/json');
  const back = new URL(safeNext(String(form.get('next') ?? ''), '/fr/profil/'), ctx.url);
  try {
    const r = await updateProfile(getDb(env), user.id, {
      handle: form.has('handle') ? String(form.get('handle') ?? '') || null : undefined,
      profilePublic: form.has('profilePublic') ? ['on', 'true', '1'].includes(String(form.getAll('profilePublic').at(-1))) : undefined, // champ caché « off » avant la case : la dernière valeur gagne
    });
    if (json) return Response.json(r);
    back.searchParams.set('ok', '1');
  } catch (e) {
    if (!(e instanceof ProfileError)) throw e;
    if (json) return Response.json({ error: e.message }, { status: e.status });
    back.searchParams.set('erreur', e.message);
  }
  return ctx.redirect(back.pathname + back.search, 303);
};
