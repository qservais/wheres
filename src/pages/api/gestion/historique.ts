import type { APIRoute } from 'astro';
import { requireAdmin } from '../../../auth/guards';
import { historyView } from '../../../domain/gestion-view';
import { memberJson } from '../../../lib/member-json';

/** Les décisions, cinquante à la fois ; `?avant=` : la valeur `next` de la page précédente. */
export const GET: APIRoute = (ctx) => {
  const me = requireAdmin(ctx);
  return memberJson(me, (db) => historyView(db, me.id, Number(ctx.url.searchParams.get('avant')) || undefined));
};
