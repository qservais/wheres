import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { requireUser } from '../../auth/guards';
import { getDb } from '../../db/client';
import { listPublishedCafes } from '../../domain/cafes';
import { confirmationFor, MAX_ACCURACY_M } from '../../domain/collection';
import { haversineMeters } from '../../lib/geo';

/**
 * POST JSON { lat, lon, accuracy } (lecture ponctuelle du scanner, « Je suis sur place ») : jamais stockée ni loggée, jamais dans l'URL.
 * Réponse { here, nearest, vague } : `here` = cafés où cette même position confirmerait une visite (règle de collection.ts, du plus proche au plus loin) ;
 * `nearest` = le café le plus proche quand aucun n'est à portée ; `vague` = position trop imprécise pour proposer quoi que ce soit.
 * Ne consigne rien : la visite se décide toujours dans POST /api/visits.
 */
export const POST: APIRoute = async (ctx) => {
  requireUser(ctx);
  const b = (await ctx.request.json().catch(() => null)) as Record<string, unknown> | null;
  const pos = { lat: Number(b?.lat ?? NaN), lon: Number(b?.lon ?? NaN), accuracy: Number(b?.accuracy ?? NaN) };
  if (!Object.values(pos).every(Number.isFinite) || Math.abs(pos.lat) > 90 || Math.abs(pos.lon) > 180 || pos.accuracy < 0) {
    return new Response('Position invalide', { status: 400 });
  }
  const vague = pos.accuracy > MAX_ACCURACY_M;
  // shortcut: toutes les fiches listées, triées en mémoire (quelques dizaines par ville) ; borner en SQL au-delà de quelques milliers.
  const near = vague ? [] : (await listPublishedCafes(getDb(env)))
    .map((c) => ({ c, name: c.name, path: `/fr/${c.countrySlug}/${c.citySlug}/${c.slug}/`, meters: Math.round(haversineMeters(pos, c)) }))
    .sort((a, b) => a.meters - b.meters);
  const here = near.filter(({ c }) => confirmationFor(c, pos) === 'confirmed').slice(0, 5);
  const out = ({ name, path, meters }: (typeof near)[number]) => ({ name, path, meters });
  return Response.json({ here: here.map(out), nearest: here.length || !near.length ? null : out(near[0]), vague }, { headers: { 'cache-control': 'private, no-store' } });
};
