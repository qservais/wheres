import type { APIRoute } from 'astro';
import { safeNext } from '../../auth/auth';
import { requireUser } from '../../auth/guards';
import { clock, DHAB_COOKIE, readState, seen, touched, writeState } from '../../lib/comme-dhab';
import { local } from '../../lib/open-status';

/** POST (+ next) → masque la suggestion « Comme d’hab ? » d'Explorer jusqu'à demain. Un cookie sur l'appareil, rien en base ni dans un journal.
 *  `action=annuler` : la suggestion masquée revient tout de suite ; le réglage durable (Paramètres) ne bouge pas.
 *  JSON si Accept: application/json, sinon 303 vers `next`.
 *  `action=vue` : la suggestion a été à l'écran aujourd'hui. `action=touche` : le membre s'en est servi. Les deux règlent l'espacement (issue 192), dans un cookie aussi. */
export const POST: APIRoute = async (ctx) => {
  const me = requireUser(ctx);
  const form = await ctx.request.formData().catch(() => null), action = form?.get('action'), today = local(clock(ctx.cookies)).day;
  if (action === 'vue' || action === 'touche') {
    const s = readState(ctx.cookies, me.id);
    writeState(ctx.cookies, ctx.url, me.id, action === 'vue' ? seen(s, today) : touched(s, today));
    ctx.locals.silent = true; // rien de ce que les pages montrent aujourd'hui n'a changé
    return new Response(null, { status: 204 });
  }
  if (action === 'annuler') {
    ctx.cookies.delete(DHAB_COOKIE, { path: '/' });
    return form?.has('next') ? ctx.redirect(safeNext(String(form.get('next')), '/fr/'), 303) : new Response(null, { status: 204 });
  }
  // L'instant, pas le jour : la suggestion revient à minuit dans la ville qu'on regarde.
  ctx.cookies.set(DHAB_COOKIE, clock(ctx.cookies).toISOString(), { path: '/', maxAge: 86_400, httpOnly: true, secure: ctx.url.protocol === 'https:', sameSite: 'lax' });
  if (ctx.request.headers.get('accept')?.includes('application/json')) return Response.json({ hidden: true });
  return ctx.redirect(safeNext(String(form?.get('next') ?? ''), '/fr/explore/'), 303);
};
