// GET /api/stickers.json : ma collection pour l'iPhone (widget « Mes stickers », autocollants iMessage). Sans compte : collection vide, l'app efface la sienne.
import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { getDb } from '../../db/client';
import { loadPassport } from '../../domain/passport';
import { mySecrets } from '../../domain/secret-stickers';
import { pocketCollection } from '../../lib/sticker-collection';

export const GET: APIRoute = async ({ locals }) => {
  const u = (locals as { user?: { id: string } | null }).user;
  const db = getDb(env);
  const body = u ? await Promise.all([loadPassport(db, u.id), mySecrets(db, u.id, 'fr')]).then(([pp, secrets]) => pocketCollection(pp, secrets.length)) : { total: 0, stickers: [] };
  return Response.json(body, { headers: { 'cache-control': 'private, no-store' } });
};
