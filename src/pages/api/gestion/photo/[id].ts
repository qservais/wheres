// Photo privée d'une proposition, pour la rédaction seulement. Jamais en cache, jamais par la clé de stockage.
import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { eq } from 'drizzle-orm';
import { requireAdmin } from '../../../../auth/guards';
import { getDb } from '../../../../db/client';
import { contributions } from '../../../../db/schema';

export const GET: APIRoute = async (ctx) => {
  requireAdmin(ctx);
  const c = await getDb(env).select({ key: contributions.photoKey }).from(contributions).where(eq(contributions.id, ctx.params.id ?? '')).get();
  const obj = c?.key ? await env.MEDIA.get(c.key) : null;
  return new Response(obj?.body ?? null, { status: obj ? 200 : 404, headers: { 'cache-control': 'private, no-store', ...(obj ? { 'content-type': 'image/webp' } : {}) } });
};
