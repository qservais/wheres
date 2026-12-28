import type { MiddlewareHandler } from 'astro';
import { env } from 'cloudflare:workers';
import { getAuth } from './auth/auth';
import { HttpError, requireRole } from './auth/guards';
import { getDb } from './db/client';
import { memberError } from './lib/member-json';
import { accountTag, headerData } from './lib/once';
import { AHEAD, LIVE, NAV } from './lib/nav';
import { evaluateSecrets, recordActivityDay, todayInBrussels } from './domain/secret-stickers';

const DOWN = '<!doctype html><html lang="fr"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><meta name="robots" content="noindex"><title>Petite panne</title><style>body{font:18px/1.5 system-ui;max-width:32rem;margin:15vh auto;padding:0 1.5rem;background:#f6efe2;color:#1d1d1b}a{color:inherit}</style><h1>La machine chauffe.</h1><p>Le site ne répond pas pour le moment. Réessaie dans quelques instants.</p><p><a href="">Réessayer</a></p></html>';

/** Lectures qui dépendent du membre (docs/api-mobile.md) : une panne n'y passe jamais pour une déconnexion. L'app effacerait l'écran du membre, viderait ses widgets, ou montrerait les avis d'un auteur qu'il a bloqué. */
const MEMBER_READ = /^\/api\/((me|favorites|visits|reviews|members|leaderboard|claims|owner|gestion|account\/export)\/|stickers\.json$)/;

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
      .catch((e) => { console.error('[auth] lecture de session impossible :', e instanceof Error ? e.message : e); return 'panne' as const; });
    if (s === 'panne' && (ctx.request.method === 'GET' || path.startsWith('/api/me/')) && MEMBER_READ.test(path)) return Response.json({ error: 'indisponible' }, { status: 503, headers: { 'retry-after': '30', 'cache-control': 'private, no-store', 'x-content-type-options': 'nosniff' } });
    if (s === 'panne') ctx.locals.authDown = true;
    else {
      ctx.locals.user = s.response?.user ?? null;
      ctx.locals.sessionStart = s.response?.session.createdAt;
      authCookies = s.headers.getSetCookie();
    }
  }

  // L'app envoie avec le cookie du moment, qui peut avoir changé de compte depuis le geste : elle dit pour qui elle écrit (accountTag), et rien n'est lu ni écrit pour un autre.
  const who = ctx.request.headers.get('x-wc-who');
  if (who !== null && path.startsWith('/api/') && !path.startsWith('/api/auth/') && !['GET', 'HEAD', 'OPTIONS'].includes(ctx.request.method)) {
    if (ctx.locals.authDown) return memberError(503, 'indisponible'); // session illisible : ni le bon compte, ni un autre
    if (who !== accountTag(ctx.locals)) return relay(memberError(409, 'autre_compte'));
  }

  try {
    // L'espace de gestion est sous /fr/profil/gestion/ (requireAdmin dans chaque page) ; /admin/ reste fermé.
    if (path.startsWith('/admin')) requireRole(ctx, 'admin');
    // Jour d'activité (sticker secret « Toujours là ») : vraie ouverture de page par un membre connecté, une fois par jour,
    // ou d'un écran natif de l'app, qui n'ouvre aucune page (/api/me/). Préchargements (Speculation Rules), autres API et requêtes non-document exclus ; ni URL, ni IP, ni appareil enregistrés.
    // Le cookie wc_day (date seule) évite une écriture D1 à chaque page.
    const today = ctx.locals.user ? todayInBrussels() : '';
    const req = ctx.request.headers;
    const realView = ctx.locals.user && ctx.request.method === 'GET' && (path.startsWith('/api/me/') || (!path.startsWith('/api/') && (req.get('sec-fetch-dest') === 'document' || req.has(NAV))))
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
    if ((ctx.locals.user || ctx.locals.authDown || res.headers.has('set-cookie')) && !res.headers.get('cache-control')?.startsWith('private')) res.headers.set('cache-control', 'private, no-store');
    // Une action réussie périme les écrans que la page garde en mémoire (src/scripts/router.ts). Une simple heure, lisible par la page ; il vit autant qu'eux.
    if (!['GET', 'HEAD', 'OPTIONS'].includes(ctx.request.method) && res.status < 400 && !ctx.locals.silent) res.headers.append('set-cookie', `wc_rev=${Date.now().toString(36)}; Path=/; Max-Age=300; SameSite=Lax${ctx.url.protocol === 'https:' ? '; Secure' : ''}`);
    // Lu d'avance alors qu'il a un sticker à attribuer (passeport) : la page est prévenue et l'ouvrira pour de vrai.
    else if (req.has(AHEAD) && ctx.locals.live) res.headers.set(LIVE, '1');
    return res;
  } catch (e) {
    if (e instanceof HttpError) return relay(e.response);
    // Sans cette réponse, Astro sert « 404 » quand la base ne répond pas : un moteur de recherche retirerait la page. 503 veut dire « reviens ».
    console.error('[panne]', path, e);
    return relay(new Response(DOWN, { status: 503, headers: { 'content-type': 'text/html; charset=utf-8', 'retry-after': '30', 'cache-control': 'private, no-store', 'x-content-type-options': 'nosniff' } }));
  }
};
