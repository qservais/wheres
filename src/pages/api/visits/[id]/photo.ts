import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { and, eq } from 'drizzle-orm';
import { requireUser } from '../../../../auth/guards';
import { getDb } from '../../../../db/client';
import { visits } from '../../../../db/schema';

/** Photo de visite : privée, servie à son auteur uniquement (404 pour tout autre). */
export const GET: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  const v = await getDb(env).select({ key: visits.photoR2Key }).from(visits)
    .where(and(eq(visits.id, ctx.params.id ?? ''), eq(visits.userId, user.id))).get();
  const obj = v?.key ? await env.MEDIA.get(v.key) : null;
  if (!obj) return new Response('Introuvable', { status: 404 });
  return new Response(obj.body, {
    headers: {
      'content-type': obj.httpMetadata?.contentType ?? 'application/octet-stream',
      'cache-control': 'private, no-store',
      'x-content-type-options': 'nosniff',
    },
  });
};
