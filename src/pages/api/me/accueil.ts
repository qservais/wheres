// GET /api/me/accueil/?ville= : l'Accueil d'un membre dans une ville. `escale` : la ville vient d'être choisie pour la première fois.
// Jamais en cache partagé. Les réglages viennent de l'appareil, comme sur le site ; aucune position n'est reçue.
import type { APIRoute } from 'astro';
import { accueilMembre, lireEdition, villes } from '../../../domain/accueil';
import { membreView, mots } from '../../../domain/accueil-view';
import { clock, reglages } from '../../../lib/comme-dhab';
import { memberError, memberJson } from '../../../lib/member-json';
import { getDb } from '../../../db/client';
import { env } from 'cloudflare:workers';

export const GET: APIRoute = async ({ locals, cookies, url }) => {
  const now = clock(cookies), ville = locals.user && (await villes(getDb(env))).find((v) => v.slug === url.searchParams.get('ville'));
  if (locals.user && !ville) return memberError(404, 'ville');
  return memberJson(locals.user, async (db, me) => { const e = await lireEdition(db, ville!, now); const m = await accueilMembre(db, me, e, reglages(cookies, me.id, now, ville!.timezone), url.searchParams.has('escale')); return membreView(e, m, await mots(db, m.selection)); });
};
