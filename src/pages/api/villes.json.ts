// GET /api/villes.json : les villes que l'on peut choisir. Une ville non publiée ou sans café n'y est jamais.
import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { getDb } from '../../db/client';
import { villes } from '../../domain/accueil';
import { villeView } from '../../domain/accueil-view';

export const GET: APIRoute = async () => Response.json({ v: 1, cities: (await villes(getDb(env))).map(villeView) }, { headers: { 'cache-control': 'public, s-maxage=300' } });
