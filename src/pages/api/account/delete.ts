import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { confirmUrl, recentLogin } from '../../../auth/guards';
import { getDb } from '../../../db/client';
import { deleteAccount } from '../../../domain/account';

// POST uniquement (contrôle d'origine de src/middleware.ts). La session disparaît avec le compte (cascade).
export const POST: APIRoute = async ({ locals, redirect }) => {
  const u = locals.user;
  if (!u) return new Response(null, { status: 401 });
  if (!recentLogin(locals)) return redirect(confirmUrl('/fr/profil/parametres/'), 303);
  await deleteAccount(getDb(env), env.MEDIA, u.id);
  return redirect('/fr/?compte=supprime', 303);
};
