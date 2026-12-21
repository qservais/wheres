import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { safeNext } from '../../auth/auth';
import { requireUser } from '../../auth/guards';
import { getDb } from '../../db/client';
import { ProfileError, updateProfile } from '../../domain/leaderboard';

// Case à cocher : champ caché « off » avant la case, la dernière valeur gagne ; absent = inchangé.
const checked = (form: FormData, k: string) => (form.has(k) ? ['on', 'true', '1'].includes(String(form.getAll(k).at(-1))) : undefined);

/**
 * POST formulaire : handle? (vide = effacer), profilePublic? et rankingOptIn? ('on'|'true'|'1' = oui, autre valeur = non, absent = inchangé), next?.
 * JSON { handle, profilePublic, rankingOptIn } (ou { error } 409/422) si Accept: application/json, sinon 303 vers `next?ok=1|erreur=…`.
 */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  const form = await ctx.request.formData().catch(() => null);
  if (!form) return new Response('Formulaire invalide', { status: 400 });
  const json = ctx.request.headers.get('accept')?.includes('application/json');
  const back = new URL(safeNext(String(form.get('next') ?? ''), '/fr/profil/parametres/'), ctx.url);
  try {
    const r = await updateProfile(getDb(env), user.id, {
      handle: form.has('handle') ? String(form.get('handle') ?? '') || null : undefined,
      profilePublic: checked(form, 'profilePublic'),
      rankingOptIn: checked(form, 'rankingOptIn'),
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
