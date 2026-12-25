import type { Db } from '../db/client';
import { loadGraph } from './linking';
import { OPEN_DAY } from './themes';

/** Pages statiques indexables (FR seule publiée). */
export const STATIC_PATHS = ['/fr/', '/fr/explore/', '/fr/carte/', '/fr/methode/', '/fr/methode/horaires/', '/fr/mentions-legales/', '/fr/confidentialite/', '/fr/conditions/'];

/** Depuis le graphe de maillage : villes, pages thématiques et quartier qui existent (au moins 3 cafés), cafés publiés (jamais de brouillon, de fiche fermée ni de pause temporaire). */
export async function sitemapUrls(db: Db): Promise<{ path: string; lastmod?: Date }[]> {
  const g = await loadGraph(db);
  return [
    ...STATIC_PATHS.map((path) => ({ path })),
    ...g.cities.flatMap((c) => [c, ...c.pages].map((p) => ({ path: p.path, lastmod: c.lastmod }))),
    ...g.cities.map((c) => ({ path: `${c.path}${OPEN_DAY.path}` })), // change chaque jour : pas de lastmod
    ...g.cafes.filter((c) => c.status === 'published').map((c) => ({ path: c.path, lastmod: c.updatedAt })),
  ];
}

const esc = (s: string) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;');

export function sitemapXml(site: URL | string, urls: { path: string; lastmod?: Date }[]): string {
  const body = urls.map((u) => `<url><loc>${esc(new URL(u.path, site).href)}</loc>${u.lastmod ? `<lastmod>${u.lastmod.toISOString().slice(0, 10)}</lastmod>` : ''}</url>`).join('\n');
  return `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${body}\n</urlset>\n`;
}

export const ROBOTS_DISALLOW = ['/admin/', '/api/', '/dev/', '/fr/passport/', '/fr/favorites/', '/fr/proprietaire/', '/fr/connexion/', '/fr/profil/'];
/** Robots des moteurs IA, autorisés explicitement (mêmes zones privées que pour tous). */
export const AI_BOTS = ['GPTBot', 'OAI-SearchBot', 'ChatGPT-User', 'ClaudeBot', 'Claude-SearchBot', 'Claude-User', 'PerplexityBot', 'Perplexity-User', 'Google-Extended', 'Applebot-Extended'];

const group = (agents: string[]) => `${agents.map((a) => `User-agent: ${a}`).join('\n')}\nAllow: /\n${ROBOTS_DISALLOW.map((p) => `Disallow: ${p}`).join('\n')}\n`;

export const robotsTxt = (site: URL | string) =>
  `${group(['*'])}\n${group(AI_BOTS)}\nSitemap: ${new URL('/sitemap.xml', site).href}\n# Guide pour les modèles de langue : ${new URL('/llms.txt', site).href}\n`;
