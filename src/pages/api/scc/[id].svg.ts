import type { APIRoute } from 'astro';
import { isSecretId } from '../../../secret/scc/catalog';
import { secretSvg } from '../../../secret/scc/svgs';

/**
 * GET /api/scc/<id>.svg[?lang=nl|en|es] : dessin d'un sticker mystère, par identifiant opaque (jamais un chemin).
 * Décision V8 : les 14 dessins sont visibles même verrouillés ; seul le dessin sort d'ici, jamais un nom, une condition ou
 * un état d'obtention (même réponse pour tous, connecté ou non). Les règles restent dans src/domain/secret-stickers.ts.
 */
export const GET: APIRoute = ({ params, url }) => {
  const id = params.id ?? '';
  if (!isSecretId(id)) return new Response('Introuvable', { status: 404 });
  return new Response(secretSvg(id, url.searchParams.get('lang')), {
    headers: {
      'content-type': 'image/svg+xml; charset=utf-8',
      'cache-control': 'public, max-age=86400',
      'content-security-policy': "default-src 'none'; style-src 'unsafe-inline'; sandbox",
      'x-content-type-options': 'nosniff',
    },
  });
};
