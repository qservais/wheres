import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { getDb } from '../db/client';
import { sitemapUrls, sitemapXml } from '../lib/sitemap';

export const GET: APIRoute = async ({ site }) =>
  new Response(sitemapXml(site!, await sitemapUrls(getDb(env))), {
    headers: { 'Content-Type': 'application/xml; charset=utf-8', 'Cache-Control': 'public, s-maxage=3600' },
  });
