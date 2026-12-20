import { and, eq } from 'drizzle-orm';
import type { Db } from '../db/client';
import { cafes, cities, countries } from '../db/schema';

/** Pages statiques indexables (FR seule publiée). */
export const STATIC_PATHS = ['/fr/', '/fr/explore/', '/fr/methode/', '/fr/mentions-legales/', '/fr/confidentialite/', '/fr/conditions/'];

/** Uniquement les villes et cafés publiés (pays publié compris) : jamais de brouillon ni de fiche fermée. */
export async function sitemapUrls(db: Db): Promise<{ path: string; lastmod?: Date }[]> {
  const cityRows = await db.select({ country: countries.slug, city: cities.slug, updatedAt: cities.updatedAt })
    .from(cities).innerJoin(countries, eq(cities.countryId, countries.id))
    .where(and(eq(cities.status, 'published'), eq(countries.status, 'published')));
  const cafeRows = await db.select({ country: countries.slug, city: cities.slug, cafe: cafes.slug, updatedAt: cafes.updatedAt })
    .from(cafes).innerJoin(cities, eq(cafes.cityId, cities.id)).innerJoin(countries, eq(cities.countryId, countries.id))
    .where(and(eq(cafes.status, 'published'), eq(cities.status, 'published'), eq(countries.status, 'published')));
  return [
    ...STATIC_PATHS.map((path) => ({ path })),
    ...cityRows.map((r) => ({ path: `/fr/${r.country}/${r.city}/`, lastmod: r.updatedAt })),
    ...cafeRows.map((r) => ({ path: `/fr/${r.country}/${r.city}/${r.cafe}/`, lastmod: r.updatedAt })),
  ];
}

const esc = (s: string) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;');

export function sitemapXml(site: URL | string, urls: { path: string; lastmod?: Date }[]): string {
  const body = urls.map((u) => `<url><loc>${esc(new URL(u.path, site).href)}</loc>${u.lastmod ? `<lastmod>${u.lastmod.toISOString().slice(0, 10)}</lastmod>` : ''}</url>`).join('\n');
  return `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${body}\n</urlset>\n`;
}

export const ROBOTS_DISALLOW = ['/admin/', '/api/', '/dev/', '/fr/passport/', '/fr/favorites/', '/fr/claim/', '/fr/owner/', '/fr/connexion/', '/fr/profil/'];

export const robotsTxt = (site: URL | string) =>
  `User-agent: *\n${ROBOTS_DISALLOW.map((p) => `Disallow: ${p}`).join('\n')}\n\nSitemap: ${new URL('/sitemap.xml', site).href}\n`;
