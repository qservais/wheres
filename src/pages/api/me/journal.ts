import type { APIRoute } from 'astro';
import { cafeJournal } from '../../../domain/me';
import { memberJson, noCafe } from '../../../lib/member-json';

/** GET ?cafeId=&apres= → { signedIn, total, passages, next } : mes passages dans ce café, notes et photos comprises. `apres` : le `next` de la tranche d'avant. */
export const GET: APIRoute = ({ locals, url }) => {
  const cafeId = url.searchParams.get('cafeId');
  return cafeId ? memberJson(locals.user, (db, me) => cafeJournal(db, me, cafeId, url.searchParams.get('apres') ?? '')) : noCafe();
};
