import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { and, eq } from 'drizzle-orm';
import { requireUser } from '../../../../auth/guards';
import { getDb } from '../../../../db/client';
import { visits } from '../../../../db/schema';

/**
 * Photo de visite : privée, servie à son auteur uniquement (404 pour tout autre).
 * Le navigateur du membre la garde (private) mais redemande à chaque fois (no-cache) : la session est revérifiée, et une photo inchangée
 * répond 304 au lieu de repartir en entier à chaque ouverture du journal.
 */
export const GET: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  const v = await getDb(env).select({ key: visits.photoR2Key }).from(visits)
    .where(and(eq(visits.id, ctx.params.id ?? ''), eq(visits.userId, user.id))).get();
  const obj = v?.key ? await env.MEDIA.get(v.key, { onlyIf: ctx.request.headers }) : null;
  if (!obj) return new Response('Introuvable', { status: 404 });
  const cache = { etag: obj.httpEtag, 'cache-control': 'private, no-cache' };
  if (!('body' in obj)) return new Response(null, { status: 304, headers: cache });
  return new Response(obj.body as ReadableStream, {
    headers: {
      ...cache,
      'content-type': obj.httpMetadata?.contentType ?? 'application/octet-stream',
      'x-content-type-options': 'nosniff',
    },
  });
};
