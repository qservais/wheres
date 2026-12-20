import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { getDb } from '../../../db/client';
import { deleteAccount } from '../../../domain/account';

type Locals = { user?: { id: string } | null };

// POST uniquement (checkOrigin d'Astro protège du CSRF). La session disparaît avec le compte (cascade).
export const POST: APIRoute = async ({ locals, redirect }) => {
  const u = (locals as Locals).user;
  if (!u) return new Response(null, { status: 401 });
  await deleteAccount(getDb(env), env.MEDIA, u.id);
  return redirect('/fr/?compte=supprime', 303);
};
