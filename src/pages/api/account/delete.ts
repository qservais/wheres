import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { confirmUrl, recentLogin, requireUser } from '../../../auth/guards';
import { getDb } from '../../../db/client';
import { deleteAccount } from '../../../domain/account';
import { memberError, wantsJson } from '../../../lib/member-json';

// POST uniquement (contrôle d'origine de src/middleware.ts). La session disparaît avec le compte (cascade).
// Accept: application/json → { deleted: true }, ou 403 { error: 'confirmer' } si la connexion date de plus de 24 h : se reconnecter, puis redemander.
export const POST: APIRoute = async (ctx) => {
  const json = wantsJson(ctx.request);
  if (!ctx.locals.user && !json) return new Response(null, { status: 401 });
  const u = requireUser(ctx);
  if (!recentLogin(ctx.locals)) return json ? memberError(403, 'confirmer', { message: 'Reconnecte-toi pour confirmer la suppression de ton compte.' }) : ctx.redirect(confirmUrl('/fr/profil/parametres/'), 303);
  await deleteAccount(getDb(env), env.MEDIA, u.id);
  return json ? Response.json({ deleted: true }) : ctx.redirect('/fr/?compte=supprime', 303);
};
