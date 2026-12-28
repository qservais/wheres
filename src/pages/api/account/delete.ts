import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { confirmUrl, recentLogin, requireUser } from '../../../auth/guards';
import { getDb } from '../../../db/client';
import { deleteAccount } from '../../../domain/account';
import { memberError, wantsJson } from '../../../lib/member-json';
import { accountTag } from '../../../lib/once';

// POST uniquement (contrôle d'origine de src/middleware.ts). La session disparaît avec le compte (cascade).
// Accept: application/json → { deleted: true }, ou 403 { error: 'confirmer' } si la connexion date de plus de 24 h : se reconnecter, puis redemander ; 409 { error: 'autre_compte' } si `who` désigne un autre compte.
export const POST: APIRoute = async (ctx) => {
  const json = wantsJson(ctx.request);
  if (!ctx.locals.user && !json) return new Response(null, { status: 401 });
  const u = requireUser(ctx);
  // `who` (JSON facultatif, 8 premiers caractères de l'id, comme la balise wc-me) : l'app a pu changer de compte entre la confirmation et l'envoi.
  const isJson = ctx.request.headers.get('content-type')?.includes('application/json');
  const { who } = ((isJson && (await ctx.request.json().catch(() => null))) || {}) as { who?: unknown };
  if (who != null && who !== accountTag(ctx.locals)) return memberError(409, 'autre_compte');
  if (!recentLogin(ctx.locals)) return json ? memberError(403, 'confirmer', { message: 'Reconnecte-toi pour confirmer la suppression de ton compte.' }) : ctx.redirect(confirmUrl('/fr/profil/parametres/'), 303);
  await deleteAccount(getDb(env), env.MEDIA, u.id);
  return json ? Response.json({ deleted: true }) : ctx.redirect('/fr/?compte=supprime', 303);
};
