import { defineMiddleware } from 'astro:middleware';
import { env } from 'cloudflare:workers';
import { getAuth } from './auth/auth';
import { HttpError, requireRole } from './auth/guards';
import { getDb } from './db/client';
import { headerData } from './lib/once';
import { evaluateSecrets, recordActivityDay, todayInBrussels } from './domain/secret-stickers';

export const onRequest = defineMiddleware(async (ctx, next) => {
  ctx.locals.user = null;
  const path = ctx.url.pathname;

  // Pas de lecture D1 pour les anonymes : seulement si un cookie de session est présent (ni pour les images publiques : photos /media/, tampons du journal).
  // Sans cette exclusion, chaque photo d'une page relisait la session en base : 32 photos sur Explorer = des dizaines de requêtes D1 en file devant la page suivante.
  if (!path.startsWith('/api/auth/') && !path.startsWith('/media/') && !path.startsWith('/api/stamp/') && !(path.startsWith('/api/scc/') && path.endsWith('.svg')) && ctx.request.headers.get('cookie')?.includes('session_token')) {
    const s = await getAuth(env, ctx.request.url).api.getSession({ headers: ctx.request.headers }).catch(() => null);
    ctx.locals.user = s?.user ?? null;
  }

  try {
    // Pas d'interface /admin/ en V1 (ops via scripts) : tout /admin/ reste réservé aux admins.
    if (path.startsWith('/admin')) requireRole(ctx, 'admin');
    // Jour d'activité (sticker secret « Toujours là ») : vraie ouverture de page par un membre connecté, une fois par jour.
    // Préchargements (Speculation Rules), API et requêtes non-document exclus ; ni URL, ni IP, ni appareil enregistrés.
    // Le cookie wc_day (date seule) évite une écriture D1 à chaque page.
    const today = ctx.locals.user ? todayInBrussels() : '';
    const req = ctx.request.headers;
    const realView = ctx.locals.user && ctx.request.method === 'GET' && !path.startsWith('/api/') && req.get('sec-fetch-dest') === 'document'
      && !/prefetch|prerender/.test(`${req.get('sec-purpose') ?? ''}${req.get('purpose') ?? ''}`) && ctx.cookies.get('wc_day')?.value !== today;
    if (realView) {
      const db = getDb(env);
      if (await recordActivityDay(db, ctx.locals.user!.id)) await evaluateSecrets(db, ctx.locals.user!.id);
      ctx.cookies.set('wc_day', today, { path: '/', maxAge: 2 * 86_400, httpOnly: true, secure: true, sameSite: 'lax' });
    }
    // En-tête d'un membre (solde, secrets non vus) : lu pendant que la page prépare le reste, plus après.
    if (ctx.locals.user && ctx.request.method === 'GET' && !path.startsWith('/api/') && req.get('accept')?.includes('text/html')) headerData(ctx.locals);
    const res = await next();
    // public/_headers ne couvre que les fichiers statiques : les réponses du Worker portent ici les mêmes en-têtes de sécurité.
    res.headers.set('x-content-type-options', 'nosniff');
    res.headers.set('referrer-policy', 'strict-origin-when-cross-origin');
    // Les photos (/media/) sont publiques et identiques pour tous : elles gardent leur cache long, même connecté.
    if (ctx.locals.user) res.headers.set('cache-control', 'private, no-store');
    return res;
  } catch (e) {
    if (e instanceof HttpError) return e.response;
    throw e;
  }
});
