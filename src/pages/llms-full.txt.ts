import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { getDb } from '../db/client';
import { loadGraph, loadSources } from '../lib/linking';
import { llmsFullTxt } from '../lib/llms';

export const GET: APIRoute = async ({ site }) => {
  const db = getDb(env);
  const g = await loadGraph(db);
  return new Response(llmsFullTxt(g, site!, await loadSources(db, g.cafes.map((c) => c.id))), {
    headers: { 'Content-Type': 'text/plain; charset=utf-8', 'Cache-Control': 'public, s-maxage=3600' },
  });
};
