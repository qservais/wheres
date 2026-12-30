// GET /api/cafes.json?city=&tags=a,b&q=&near=lat,lon — cafés listés. `near` sert au tri et n'est jamais loggé ni stocké.
import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { getDb } from '../../db/client';
import { appTimes, listPublishedCafes, openingTimes, photoUrl } from '../../domain/cafes';
import { cafeTallies } from '../../domain/likes';
import { haversineMeters } from '../../lib/geo';

export const GET: APIRoute = async ({ url }) => {
  const sp = url.searchParams;
  const tags = (sp.get('tags') ?? '').split(',').map((t) => t.trim()).filter(Boolean).slice(0, 10);
  const db = getDb(env);
  const [times, tallies, list] = await Promise.all([openingTimes(db), cafeTallies(db), listPublishedCafes(db, { citySlug: sp.get('city') || undefined, tags, q: sp.get('q')?.slice(0, 80) || undefined })]);

  const m = /^(-?\d{1,2}(?:\.\d+)?),(-?\d{1,3}(?:\.\d+)?)$/.exec(sp.get('near') ?? '');
  const near = m && Math.abs(+m[1]) <= 90 && Math.abs(+m[2]) <= 180 ? { lat: +m[1], lon: +m[2] } : null;
  const cafes = list.map(({ photo, ...c }) => ({
    ...c, ...appTimes(times(c.id), undefined, c.countrySlug), photo: photo ? { url: photoUrl(photo), thumb: photoUrl(photo, 320), author: photo.author, platform: photo.platform, focal: photo.focal ?? null } : null,
    // Tris « Les plus aimés » et « Les plus visités », les mêmes nombres que sur le site : des membres distincts, jamais qui.
    likes: tallies.likes.get(c.id) ?? 0, visites: tallies.visites.get(c.id) ?? 0,
    ...(near ? { distance_m: Math.round(haversineMeters(near, c)) } : {}),
  }));
  if (near) cafes.sort((a, b) => a.distance_m! - b.distance_m!);

  // `v` : version du contrat lu par les apps (docs/api-mobile.md). Les lecteurs en place ne lisent que `cafes`.
  return Response.json({ v: 1, cafes }, {
    // Réponse personnalisée par la position : jamais en cache partagé.
    headers: { 'cache-control': near ? 'private, no-store' : 'public, s-maxage=300' },
  });
};
