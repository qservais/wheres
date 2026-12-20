// Photos publiques des fiches (toutes en .webp : l'extension dans le nom de fichier évite la règle trailingSlash), servies depuis R2. Seules les photos `active` en base sont servies (retrait = 404 immédiat).
import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { and, eq } from 'drizzle-orm';
import { getDb } from '../../db/client';
import { cafeMedia } from '../../db/schema';

export const GET: APIRoute = async ({ params }) => {
  const key = `${params.key ?? ''}.webp`;
  if (!key.startsWith('cafes/') || key.includes('..')) return new Response(null, { status: 404 });
  const row = await getDb(env).select({ id: cafeMedia.id }).from(cafeMedia)
    .where(and(eq(cafeMedia.r2Key, key), eq(cafeMedia.status, 'active'))).get();
  if (!row) return new Response(null, { status: 404 });
  const obj = await env.MEDIA.get(key);
  if (!obj) return new Response(null, { status: 404 });
  return new Response(obj.body, {
    headers: {
      'content-type': obj.httpMetadata?.contentType ?? 'image/webp',
      'cache-control': 'public, max-age=3600, s-maxage=86400',
      etag: obj.httpEtag,
    },
  });
};
