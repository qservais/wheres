import type { APIRoute } from 'astro';
import { JOURNAL_CURSOR } from '../../../domain/collection';
import { journalView } from '../../../domain/me';
import { badCursor, memberJson } from '../../../lib/member-json';

/** GET ?cafeId=&ville=&statut=&annee=&apres= → mes passages, notes et photos comprises, par tranches de 30 (`apres` : le `next` d'avant ; illisible : 400). Sans `cafeId`, la première tranche porte aussi `filters` et `cafes` ; avec lui, `friendsHere` (« lea et 2 amis ont un tampon ici. », ou null). */
export const GET: APIRoute = ({ locals, url }) => {
  const q = (k: string) => url.searchParams.get(k) ?? '';
  if (q('apres') && !JOURNAL_CURSOR.test(q('apres'))) return badCursor();
  return memberJson(locals.user, (db, me) => journalView(db, me, { ville: q('ville'), statut: q('statut'), annee: q('annee'), cafe: q('cafeId') }, q('apres')));
};
