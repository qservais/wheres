// GET /api/proximite.json : ce que mon passeport dit de chaque café, pour les notifications de proximité de l'iPhone (NearbyPlugin.swift).
// Tous les cafés du guide, sans recevoir de position : le choix se fait sur l'appareil. Sans compte : rien, les messages restent neutres.
import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { getDb } from '../../db/client';
import { loadGuide } from '../../domain/badges';
import { listPublishedCafes } from '../../domain/cafes';
import { loadPassport } from '../../domain/passport';
import { nearbyHints } from '../../lib/sticker-collection';

export const GET: APIRoute = async ({ locals }) => {
  const u = (locals as { user?: { id: string } | null }).user;
  const db = getDb(env);
  const cafes = u ? await Promise.all([listPublishedCafes(db), loadPassport(db, u.id), loadGuide(db)])
    .then(([list, pp, [refs]]) => nearbyHints(list, pp, new Set(refs.flatMap((r) => r.cafeIds)))) : {};
  return Response.json({ cafes }, { headers: { 'cache-control': 'private, no-store' } });
};
