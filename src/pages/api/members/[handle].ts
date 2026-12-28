import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { getDb } from '../../../db/client';
import { memberView } from '../../../domain/member-page';
import { memberError, memberJson } from '../../../lib/member-json';

/** Page publique d'un membre. 404 : profil privé ou inconnu, sans distinguer. */
export const GET: APIRoute = async ({ params, locals }) => {
  const view = await memberView(getDb(env), params.handle ?? '', locals.user);
  return view ? memberJson(locals.user, async () => view, async () => view) : memberError(404, 'not_found');
};
