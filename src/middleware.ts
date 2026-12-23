import type { MiddlewareHandler } from 'astro';
import { env } from 'cloudflare:workers';
import { getAuth } from './auth/auth';
import { HttpError, requireRole } from './auth/guards';
import { getDb } from './db/client';
import { headerData } from './lib/once';
import { AHEAD } from './scripts/tab-ahead';
import { evaluateSecrets, recordActivityDay, todayInBrussels } from './domain/secret-stickers';

export const onRequest: MiddlewareHandler = async (ctx, next) => {
  ctx.locals.user = null;
  const path = ctx.url.pathname;
  // Le contrôle d'origine d'Astro (checkOrigin) ne regarde que les corps de formulaire : ici, la même règle pour toute requête qui écrit,
  // JSON ou sans corps compris. La désinscription en un clic et /api/auth/* sont servies avant Astro (src/worker.ts) et ne passent pas ici.
  if (!['GET', 'HEAD', 'OPTIONS'].includes(ctx.request.method)) {
    const site = ctx.request.headers.get('sec-fetch-site'), origin = ctx.request.headers.get('origin');
    if (site ? site !== 'same-origin' && site !== 'none' : origin && origin !== ctx.url.origin) return new Response('Origine refusée', { status: 403 });
  }
  // Better Auth prolonge la session (ou efface un cookie périmé) par des Set-Cookie sur sa propre réponse : sans ce relais,
  // le navigateur gardait l'échéance posée à la connexion et le membre était déconnecté d'un coup.
  let authCookies: string[] = [];
  const relay = (res: Response) => { for (const c of authCookies) res.headers.append('set-cookie', c); return res; };

  // Pas de lecture D1 pour les anonymes : seulement si un cookie de session est présent (ni pour les images publiques : photos /media/, tampons du journal).
  // Sans cette exclusion, chaque photo d'une page relisait la session en base : 32 photos sur Explorer = des dizaines de requêtes D1 en file devant la page suivante.
  if (!path.startsWith('/api/auth/') && !path.startsWith('/media/') && !path.startsWith('/api/stamp/') && !(path.startsWith('/api/scc/') && path.endsWith('.svg')) && ctx.request.headers.get('cookie')?.includes('session_token')) {
    // Une panne de lecture laisse le membre invité le temps de la requête, mais elle se voit dans les journaux (message seul, jamais le cookie).
    const s = await getAuth(env, ctx.request.url).api.getSession({ headers: ctx.request.headers, returnHeaders: true })
      .catch((e) => { console.error('[auth] lecture de session impossible :', e instanceof Error ? e.message : e); return null; });
    ctx.locals.user = s?.response?.user ?? null;
    ctx.locals.sessionStart = s?.response?.session.createdAt;
    authCookies = s?.headers.getSetCookie() ?? [];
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
    const res = relay(await next());
    // public/_headers ne couvre que les fichiers statiques : les réponses du Worker portent ici les mêmes en-têtes de sécurité.
    res.headers.set('x-content-type-options', 'nosniff');
    res.headers.set('referrer-policy', 'strict-origin-when-cross-origin');
    // Aucune page ne s'affiche dans le cadre d'un autre site (habillage de la connexion) ; les SVG servis gardent leur propre politique.
    if (!res.headers.has('content-security-policy')) res.headers.set('content-security-policy', "frame-ancestors 'none'");
    // Les photos (/media/) sont publiques et identiques pour tous : elles gardent leur cache long, même connecté.
    // Une réponse qui pose un cookie ne va jamais dans un cache partagé.
    // Une réponse déjà « private » garde sa consigne (photo du journal : private, no-cache).
    if ((ctx.locals.user || res.headers.has('set-cookie')) && !res.headers.get('cache-control')?.startsWith('private')) res.headers.set('cache-control', 'private, no-store');
    // Une action réussie périme les onglets préparés d'avance (src/scripts/tab-ahead.ts) : ils ne valent que pour le cookie qui les a demandés. Il vit autant qu'eux, même si l'app est fermée entre-temps. Une simple heure, lisible par la page, qui sait ainsi que ses copies sont périmées.
    if (!['GET', 'HEAD', 'OPTIONS'].includes(ctx.request.method) && res.status < 400) res.headers.append('set-cookie', `wc_rev=${Date.now().toString(36)}; Path=/; Max-Age=300; SameSite=Lax${ctx.url.protocol === 'https:' ? '; Secure' : ''}`);
    // Onglet demandé d'avance : gardé cinq minutes par ce navigateur seulement. Le passeport qui a un sticker à attribuer s'y refuse (locals.live).
    else if (ctx.request.headers.has(AHEAD) && /^\/[a-z]{2}\/(explore|carte|passport|profil)\/$/.test(path) && res.status === 200 && !res.headers.has('set-cookie') && !ctx.locals.live) {
      res.headers.set('cache-control', 'private, max-age=300');
      res.headers.append('vary', 'Cookie');
    }
    return res;
  } catch (e) {
    if (e instanceof HttpError) return relay(e.response);
    throw e;
  }
};
