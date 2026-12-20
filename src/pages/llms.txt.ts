import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { getDb } from '../db/client';
import { loadGraph } from '../lib/linking';
import { llmsTxt } from '../lib/llms';

export const GET: APIRoute = async ({ site }) =>
  new Response(llmsTxt(await loadGraph(getDb(env)), site!), {
    headers: { 'Content-Type': 'text/plain; charset=utf-8', 'Cache-Control': 'public, s-maxage=3600' },
  });
