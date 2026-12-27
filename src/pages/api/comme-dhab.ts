import type { APIRoute } from 'astro';
import { safeNext } from '../../auth/auth';
import { requireUser } from '../../auth/guards';
import { clock, DHAB_COOKIE } from '../../lib/comme-dhab';
import { local } from '../../lib/open-status';

/** POST (+ next) → masque la suggestion « Comme d’hab ? » d'Explorer jusqu'à demain. Un cookie sur l'appareil, rien en base ni dans un journal.
 *  JSON si Accept: application/json, sinon 303 vers `next`. Le réglage durable est la phase 4 (issue 192). */
export const POST: APIRoute = async (ctx) => {
  requireUser(ctx);
  const form = await ctx.request.formData().catch(() => null);
  ctx.cookies.set(DHAB_COOKIE, local(clock(ctx.cookies)).day, { path: '/', maxAge: 86_400, httpOnly: true, secure: ctx.url.protocol === 'https:', sameSite: 'lax' });
  if (ctx.request.headers.get('accept')?.includes('application/json')) return Response.json({ hidden: true });
  return ctx.redirect(safeNext(String(form?.get('next') ?? ''), '/fr/explore/'), 303);
};
