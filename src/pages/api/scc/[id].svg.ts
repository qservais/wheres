import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { and, eq } from 'drizzle-orm';
import { getDb } from '../../../db/client';
import { secretStickers } from '../../../db/schema';
import { isSecretId } from '../../../secret/scc/catalog';
import { secretSvg } from '../../../secret/scc/svgs';

/** Même réponse pour : anonyme, sticker inconnu, sticker d'un autre membre ou pas encore obtenu (aucune fuite d'existence). */
const notFound = () => new Response('Introuvable', { status: 404, headers: { 'cache-control': 'private, no-store' } });

/** GET /api/scc/<id>.svg[?lang=nl|en|es] : visuel d'un sticker secret, servi seulement à son propriétaire. Identifiant opaque, jamais un chemin. */
export const GET: APIRoute = async ({ params, locals, url }) => {
  const id = params.id ?? '';
  if (!locals.user || !isSecretId(id)) return notFound();
  const owned = await getDb(env).select({ id: secretStickers.stickerId }).from(secretStickers)
    .where(and(eq(secretStickers.userId, locals.user.id), eq(secretStickers.stickerId, id))).get();
  if (!owned) return notFound();
  // ?lang=nl|en|es : variante internationale, après le même contrôle de propriété.
  return new Response(secretSvg(id, url.searchParams.get('lang')), {
    headers: {
      'content-type': 'image/svg+xml; charset=utf-8',
      'cache-control': 'private, no-store',
      'content-security-policy': "default-src 'none'; style-src 'unsafe-inline'; sandbox",
      'x-content-type-options': 'nosniff',
    },
  });
};
