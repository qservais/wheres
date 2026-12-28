// Réponse d'une lecture de membre pour l'app (src/pages/api/me/) : 200 avec ou sans session, jamais de redirection, jamais de cache partagé.
import { env } from 'cloudflare:workers';
import type { SessionUser } from '../auth/auth';
import { getDb, type Db } from '../db/client';

const headers = { 'cache-control': 'private, no-store' };
export async function memberJson(me: SessionUser | null | undefined, read: (db: Db, me: SessionUser) => Promise<object>, guest?: (db: Db) => Promise<object>) {
  const body = me ? await read(getDb(env), me) : await guest?.(getDb(env));
  return Response.json({ signedIn: !!me, ...body }, { headers });
}
const bad = (error: string) => Response.json({ error }, { status: 400, headers });
export const noCafe = () => bad('cafeId requis');
export const badCursor = () => bad('apres invalide');
