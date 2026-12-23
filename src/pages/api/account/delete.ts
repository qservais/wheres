import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { getDb } from '../../../db/client';
import { deleteAccount } from '../../../domain/account';

// POST uniquement (contrôle d'origine de src/middleware.ts). La session disparaît avec le compte (cascade).
export const POST: APIRoute = async ({ locals, redirect }) => {
  const u = locals.user;
  if (!u) return new Response(null, { status: 401 });
  // Geste sans retour : une session ouverte il y a plus de 24 h (téléphone prêté, cookie volé) ne suffit pas, on repasse par la connexion.
  if (!(Date.now() - Number(locals.sessionStart) < 24 * 60 * 60 * 1000)) return redirect('/fr/connexion/?next=%2Ffr%2Fprofil%2Fparametres%2F&erreur=confirmer', 303);
  await deleteAccount(getDb(env), env.MEDIA, u.id);
  return redirect('/fr/?compte=supprime', 303);
};
