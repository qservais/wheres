import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { and, eq } from 'drizzle-orm';
import { getDb } from '../../../../db/client';
import { secretStickers } from '../../../../db/schema';
import { secretPng } from '../../../../secret/scc/pngs';

/** GET → l'image d'un sticker secret, pour qui l'a obtenu. Pas obtenu, inconnu ou sans session : la même 404, qui ne dit pas lequel. */
export const GET: APIRoute = async ({ locals, params }) => {
  const id = params.id ?? '';
  const mine = locals.user && await getDb(env).select({ id: secretStickers.stickerId }).from(secretStickers).where(and(eq(secretStickers.userId, locals.user.id), eq(secretStickers.stickerId, id))).get();
  const png = mine ? await secretPng(id) : null;
  return png ? new Response(png, { headers: { 'content-type': 'image/png', 'cache-control': 'private, max-age=86400' } })
    : new Response('Introuvable', { status: 404, headers: { 'cache-control': 'private, no-store' } });
};
