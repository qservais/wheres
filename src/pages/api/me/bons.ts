import type { APIRoute } from 'astro';
import { cafeBon } from '../../../domain/me';
import { memberJson, noCafe } from '../../../lib/member-json';

/** GET ?cafeId= → { signedIn, count, bon } : le bon utilisable à cette adresse, sans son code, ou null. */
export const GET: APIRoute = ({ locals, url }) => {
  const cafeId = url.searchParams.get('cafeId');
  return cafeId ? memberJson(locals.user, (db, me) => cafeBon(db, me, cafeId)) : noCafe();
};
