import { env } from 'cloudflare:workers';
import { applyD1Migrations } from 'cloudflare:test';
import { beforeAll, describe, expect, it } from 'vitest';
import { getDb } from '../../src/db/client';
import * as schema from '../../src/db/schema';
import { GET as robotsGET } from '../../src/pages/robots.txt';
import { GET as sitemapGET } from '../../src/pages/sitemap.xml';
import { GET as llmsGET } from '../../src/pages/llms.txt';
import { GET as llmsFullGET } from '../../src/pages/llms-full.txt';
import { GET as maillageGET } from '../../src/pages/maillage.json';

const db = getDb(env);
const now = new Date('2026-12-20T12:00:00Z');
const site = new URL('https://wheres.coffee');

beforeAll(async () => {
  await applyD1Migrations(env.DB, env.TEST_MIGRATIONS);
  await db.insert(schema.countries).values({ id: 'c1', slug: 'belgique', nameFr: 'Belgique', currency: 'EUR', status: 'published' });
  await db.insert(schema.cities).values([
    { id: 'ci1', countryId: 'c1', slug: 'liege', nameFr: 'Liège', lat: 50.63, lon: 5.57, status: 'published', updatedAt: now },
    { id: 'ci2', countryId: 'c1', slug: 'bruxelles', nameFr: 'Bruxelles', lat: 50.85, lon: 4.35, status: 'draft', updatedAt: now },
  ]);
  const statuses = ['published', 'draft', 'to_verify', 'temp_closed', 'closed'] as const;
  await db.insert(schema.cafes).values(statuses.map((status) => ({ id: status, cityId: 'ci1', slug: `cafe-${status}`, name: status, address: 'x', lat: 50.6, lon: 5.5, status, createdAt: now, updatedAt: now })));
  await db.insert(schema.cafes).values({ id: 'bx', cityId: 'ci2', slug: 'cafe-bx', name: 'bx', address: 'x', lat: 50.8, lon: 4.3, status: 'published', createdAt: now, updatedAt: now });
});

describe('sitemap et robots', () => {
  it('le sitemap ne liste que les villes et cafés publiés, plus les pages statiques', async () => {
    const xml = await (await sitemapGET({ site } as never)).text();
    const locs = [...xml.matchAll(/<loc>([^<]+)<\/loc>/g)].map((m) => m[1]);
    expect(locs).toContain('https://wheres.coffee/fr/belgique/liege/');
    expect(locs).toContain('https://wheres.coffee/fr/belgique/liege/cafe-published/');
    expect(locs).toContain('https://wheres.coffee/fr/mentions-legales/');
    expect(locs).toContain('https://wheres.coffee/fr/methode/');
    expect(locs).toContain('https://wheres.coffee/fr/methode/horaires/');
    expect(locs.filter((l) => l.includes('/cafe-'))).toEqual(['https://wheres.coffee/fr/belgique/liege/cafe-published/']);
    expect(xml).not.toContain('bruxelles');
  });

  it('robots.txt interdit les zones privées et pointe le sitemap', async () => {
    const txt = await (await robotsGET({ site } as never)).text();
    for (const p of ['/admin/', '/api/', '/fr/passport/', '/fr/favorites/', '/fr/proprietaire/']) expect(txt).toContain(`Disallow: ${p}\n`);
    for (const gone of ['/fr/claim/', '/fr/owner/', '/fr/membres/']) expect(txt).not.toContain(gone); // chemins périmés ; un Disallow sur /membres/ cacherait son noindex
    expect(txt).toContain('Sitemap: https://wheres.coffee/sitemap.xml');
    for (const bot of ['GPTBot', 'ClaudeBot', 'PerplexityBot', 'Google-Extended']) expect(txt).toContain(`User-agent: ${bot}\n`);
  });

  it('llms.txt, llms-full.txt et maillage.json : depuis la D1, sans café non publié', async () => {
    const llms = await (await llmsGET({ site } as never)).text();
    expect(llms).toMatch(/^# Where's Coffee\?\n\n> /);
    expect(llms).toContain('- [Les meilleurs cafés de Liège](https://wheres.coffee/fr/belgique/liege/): 2 cafés, Belgique');
    expect(llms).toContain('contact@wheres.coffee');
    const full = await (await llmsFullGET({ site } as never)).text();
    const graph = await (await maillageGET({ site } as never)).json() as { cafes: { url: string }[] };
    for (const out of [llms, full, JSON.stringify(graph)]) {
      expect(out).toContain('/cafe-published/');
      for (const bad of ['cafe-draft', 'cafe-to_verify', 'cafe-closed', 'cafe-bx', 'bruxelles']) expect(out).not.toContain(bad);
    }
    expect(graph.cafes.map((c) => c.url).sort()).toEqual(['https://wheres.coffee/fr/belgique/liege/cafe-published/', 'https://wheres.coffee/fr/belgique/liege/cafe-temp_closed/']);
  });
});
