import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { and, eq } from 'drizzle-orm';
import { getDb } from '../../../db/client';
import { secretStickers } from '../../../db/schema';
import { isSecretId } from '../../../secret/scc/catalog';
import { SECRET_SVGS } from '../../../secret/scc/svgs';

/** Même réponse pour : anonyme, sticker inconnu, sticker d'un autre membre ou pas encore obtenu (aucune fuite d'existence). */
const notFound = () => new Response('Introuvable', { status: 404, headers: { 'cache-control': 'private, no-store' } });

/** GET /api/scc/<id>.svg : visuel d'un sticker secret, servi seulement à son propriétaire. Identifiant opaque, jamais un chemin. */
export const GET: APIRoute = async ({ params, locals }) => {
  const id = params.id ?? '';
  if (!locals.user || !isSecretId(id)) return notFound();
  const owned = await getDb(env).select({ id: secretStickers.stickerId }).from(secretStickers)
    .where(and(eq(secretStickers.userId, locals.user.id), eq(secretStickers.stickerId, id))).get();
  if (!owned) return notFound();
  return new Response(SECRET_SVGS[id], {
    headers: {
      'content-type': 'image/svg+xml; charset=utf-8',
      'cache-control': 'private, no-store',
      'content-security-policy': "default-src 'none'; style-src 'unsafe-inline'; sandbox",
      'x-content-type-options': 'nosniff',
    },
  });
};
