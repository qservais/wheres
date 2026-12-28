import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { recentLogin, requireAdmin } from '../../../../auth/guards';
import { OpsError } from '../../../../domain/cafe-ops';
import { detailView } from '../../../../domain/gestion-view';
import { memberError, memberJson } from '../../../../lib/member-json';

/** Une proposition, pour la rédaction : avant, après, signalements proches, décisions, et ce qu'on peut faire. */
export const GET: APIRoute = async (ctx) => {
  const me = requireAdmin(ctx);
  try { return await memberJson(me, (db) => detailView(db, env.MEDIA, ctx.params.id ?? '', me.id, recentLogin(ctx.locals))); } catch (e) {
    if (e instanceof OpsError) return memberError(404, 'not_found');
    throw e;
  }
};
