// Photos publiques des fiches (toutes en .webp : l'extension dans le nom de fichier évite la règle trailingSlash), servies depuis R2. Seules les photos `active` en base sont servies.
// Variantes : `<clé>.w320.webp` etc., et `<clé>.og.jpg` pour le partage (route [...key].jpg.ts), générées en amont (scripts/ops/media-variants.ts) ; variante absente = original, en cache court.
// Cache périphérique (caches.default) : un Worker passe avant le cache Cloudflare, `s-maxage` seul n'y met rien. Un retrait reste donc visible jusqu'à 24 h par centre de données.
import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { and, eq } from 'drizzle-orm';
import { getDb } from '../../db/client';
import { cafeMedia } from '../../db/schema';
import { PHOTO_WIDTHS } from '../../domain/cafes';

const VARIANT = new RegExp(`\\.(w(${PHOTO_WIDTHS.join('|')})\\.webp|(?:f\\d+-\\d+\\.)?og\\.jpg)$`);

export const media = (ext: '.webp' | '.jpg'): APIRoute => async ({ params, request, locals }) => {
  const key = `${params.key ?? ''}${ext}`;
  if (!key.startsWith('cafes/') || key.includes('..')) return new Response(null, { status: 404 });
  const cache = request ? (caches as unknown as { default: Cache }).default : null;
  const hit = await cache?.match(request);
  if (hit) return new Response(hit.body, hit); // copie : les en-têtes d'une réponse du cache ne sont pas modifiables
  const base = key.replace(VARIANT, '.webp');
  const row = await getDb(env).select({ id: cafeMedia.id }).from(cafeMedia)
    .where(and(eq(cafeMedia.r2Key, base), eq(cafeMedia.status, 'active'))).get();
  if (!row) return new Response(null, { status: 404 });
  let obj = await env.MEDIA.get(key);
  const fallback = !obj && key !== base;
  if (fallback) obj = await env.MEDIA.get(base);
  if (!obj) return new Response(null, { status: 404 });
  const res = new Response(obj.body, {
    headers: {
      'content-type': obj.httpMetadata?.contentType ?? 'image/webp',
      // Immuable : l'URL porte une version (?v=, voir photoUrl). Sans ?v ou en repli : cache court.
      'cache-control': fallback || !new URL(request?.url ?? 'http://x').searchParams.has('v')
        ? 'public, max-age=300'
        : 'public, max-age=31536000, s-maxage=86400, immutable',
      etag: obj.httpEtag,
    },
  });
  if (cache && request.method === 'GET') locals.cfContext.waitUntil(cache.put(request, res.clone())); // cache.put refuse un HEAD
  return res;
};
export const GET = media('.webp');
