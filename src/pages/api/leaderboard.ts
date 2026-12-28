import type { APIRoute } from 'astro';
import { rankingView } from '../../domain/member-page';
import { memberJson } from '../../lib/member-json';

/** Classement (?periode=mois ou ?ville=slug), lisible sans compte. `me` : la place de qui le lit, null pour un invité. */
export const GET: APIRoute = ({ url, locals }) => {
  const month = url.searchParams.get('periode') === 'mois', city = url.searchParams.get('ville');
  return memberJson(locals.user, (db, me) => rankingView(db, me, month, city), (db) => rankingView(db, null, month, city));
};
