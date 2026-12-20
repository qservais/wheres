import { defineMiddleware } from 'astro:middleware';
import { env } from 'cloudflare:workers';
import { getAuth } from './auth/auth';
import { HttpError, requireRole } from './auth/guards';

export const onRequest = defineMiddleware(async (ctx, next) => {
  ctx.locals.user = null;
  const path = ctx.url.pathname;

  // Pas de lecture D1 pour les anonymes : seulement si un cookie de session est présent.
  if (!path.startsWith('/api/auth/') && ctx.request.headers.get('cookie')?.includes('session_token')) {
    const s = await getAuth(env, ctx.request.url).api.getSession({ headers: ctx.request.headers }).catch(() => null);
    ctx.locals.user = s?.user ?? null;
  }

  try {
    // Pas d'interface /admin/ en V1 (ops via scripts) : tout /admin/ reste réservé aux admins.
    if (path.startsWith('/admin')) requireRole(ctx, 'admin');
    const res = await next();
    if (ctx.locals.user) res.headers.set('cache-control', 'private, no-store');
    return res;
  } catch (e) {
    if (e instanceof HttpError) return e.response;
    throw e;
  }
});
