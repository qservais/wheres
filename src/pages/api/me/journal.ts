import type { APIRoute } from 'astro';
import { journalView } from '../../../domain/me';
import { memberJson } from '../../../lib/member-json';

/** GET ?cafeId=&ville=&statut=&annee=&apres= → mes passages, notes et photos comprises, par tranches de 30 (`apres` : le `next` d'avant). Sans `cafeId`, la première tranche porte aussi `filters` et `cafes`. */
export const GET: APIRoute = ({ locals, url }) => {
  const q = (k: string) => url.searchParams.get(k) ?? '';
  return memberJson(locals.user, (db, me) => journalView(db, me, { ville: q('ville'), statut: q('statut'), annee: q('annee'), cafe: q('cafeId') }, q('apres')));
};
