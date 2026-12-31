// GET /api/accueil/{ville}.json : l'Accueil d'un invité pour l'app. Public, sans compte ni position. Le cache ne dépasse jamais le début ou la fin d'une sélection.
import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { getDb } from '../../../db/client';
import { accueilPublic, lireEdition, villes } from '../../../domain/accueil';
import { editionView, mots } from '../../../domain/accueil-view';
import { cacheJusqua } from '../../../domain/selections';
import { clock } from '../../../lib/comme-dhab';

export const GET: APIRoute = async ({ params, cookies }) => {
  const db = getDb(env), now = clock(cookies), ville = (await villes(db)).find((v) => v.slug === params.city);
  if (!ville) return Response.json({ error: 'not_found' }, { status: 404 });
  const e = await lireEdition(db, ville, now);
  const a = accueilPublic(e);
  return Response.json(editionView(e, a, await mots(db, a.selection)), { headers: { 'cache-control': cacheJusqua(e.next, now) } });
};
