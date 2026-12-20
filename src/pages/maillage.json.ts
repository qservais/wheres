import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { getDb } from '../db/client';
import { graphJson, loadGraph } from '../lib/linking';

export const GET: APIRoute = async ({ site }) =>
  new Response(JSON.stringify(graphJson(await loadGraph(getDb(env)), site!)), {
    headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'public, s-maxage=3600', 'Access-Control-Allow-Origin': '*' },
  });
