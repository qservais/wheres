// GET /api/cafes/{ville}/{cafe}.json — détail public d'un café pour les apps natives (docs/api-mobile.md). Aucune session n'est lue ici.
import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { getDb } from '../../../../db/client';
import { cafeContract } from '../../../../domain/cafe-contract';
import { groupsOf } from '../../../../domain/cafe-groups';
import { getCafe, getCity, listedCafes } from '../../../../domain/cafes';
import { cafeRegulars } from '../../../../domain/leaderboard';
import { listReviews, tagCounts } from '../../../../domain/reviews';

const SLUG = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;
const ok = (s: string | undefined): s is string => !!s && s.length <= 80 && SLUG.test(s);

export const GET: APIRoute = async ({ params, site, url }) => {
  const db = getDb(env);
  // Mêmes conditions que la fiche web : statut visible, ville et pays publiés.
  const cafe = ok(params.city) && ok(params.cafe) ? await getCafe(db, params.city, params.cafe) : null;
  if (!cafe || !(await getCity(db, cafe.countrySlug, cafe.citySlug))) return Response.json({ error: 'not_found' }, { status: 404 });
  const [city, regulars, reviews, reviewTags, groups] = await Promise.all([
    listedCafes(db, cafe.citySlug), cafeRegulars(db, cafe.id, { limit: 5 }), listReviews(db, cafe.id, 20), tagCounts(db, cafe.id), groupsOf(db),
  ]);
  return Response.json(cafeContract(cafe, { now: new Date(), site: site ?? url.origin, around: { city, regulars, reviews, reviewTags, groups } }), { headers: { 'cache-control': 'public, s-maxage=300' } });
};
