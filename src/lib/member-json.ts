// Réponse d'une lecture de membre pour l'app (src/pages/api/me/) : 200 avec ou sans session, jamais de redirection, jamais de cache partagé.
import { env } from 'cloudflare:workers';
import type { SessionUser } from '../auth/auth';
import { getDb, type Db } from '../db/client';

const headers = { 'cache-control': 'private, no-store' };
export async function memberJson(me: SessionUser | null | undefined, read: (db: Db, me: SessionUser) => Promise<object>, guest?: (db: Db) => Promise<object>) {
  const body = me ? await read(getDb(env), me) : await guest?.(getDb(env));
  return Response.json({ signedIn: !!me, ...body }, { headers });
}
/** Refus en JSON. `more` : un code ou un message de plus, selon la route. */
export const memberError = (status: number, error: string, more?: object) => Response.json({ error, ...more }, { status, headers });
export const noCafe = () => memberError(400, 'cafeId requis');
export const badCursor = () => memberError(400, 'apres invalide');
/** L'app demande du JSON ; un formulaire du site attend une redirection. */
export const wantsJson = (request: Request) => !!request.headers.get('accept')?.includes('application/json');
