import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { requireUser } from '../../../auth/guards';
import { getDb } from '../../../db/client';
import { markSecretsSeen, mySecrets } from '../../../domain/secret-stickers';

const priv = { 'cache-control': 'private, no-store' };

/** GET : révélations en attente du membre (noms et phrases de ses propres stickers seulement). */
export const GET: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  const unseen = (await mySecrets(getDb(env), user.id)).filter((x) => !x.seen).map(({ id, name, message }) => ({ id, name, message, img: `/api/scc/${id}.svg` }));
  return Response.json({ unseen }, { headers: priv });
};

/** POST : la révélation a été montrée ; elle ne revient ni au rechargement ni à la connexion suivante. */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  await markSecretsSeen(getDb(env), user.id);
  return new Response(null, { status: 204, headers: priv });
};
