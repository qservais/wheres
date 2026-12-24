// Point d'entrée Worker : le fetch reste celui d'Astro, on ajoute le handler `scheduled` (crons de wrangler.jsonc).
import { handle } from '@astrojs/cloudflare/handler';
import { getAuth } from './auth/auth';
import { getDb } from './db/client';
import { KING_FROM } from './lib/features';
import { appLinks, type AppLinksEnv } from './lib/app-links';
import { purgeClaimProofs } from './domain/claims';
import { closeKingWeeks } from './domain/king';
import { purgeContributionPhotos } from './domain/contributions';
import { sendMonthlyRecaps, unsubscribe } from './domain/recap';
import { markStalePlaceLinks } from './providers/place-provider';

export default {
  // Better Auth sert ses chemins sans barre finale (/api/auth/callback/google est déclaré ainsi chez Google) :
  // on les lui passe avant le routage Astro (trailingSlash: 'always').
  fetch: (request, env, ctx) => {
    const url = new URL(request.url);
    // Fichier haché d'une ancienne version (onglet resté ouvert après un déploiement) : un 404 nu, pas le rendu de la page 404.
    // Un fichier présent est servi avant le Worker et n'arrive jamais ici.
    if (url.pathname.startsWith('/_astro/')) return new Response(null, { status: 404 });
    // www → domaine nu (une seule URL canonique).
    if (url.hostname === 'www.wheres.coffee') { url.hostname = 'wheres.coffee'; return Response.redirect(url.toString(), 301); }
    // Liens universels : chemins sans barre finale, eux aussi servis avant Astro. Variables optionnelles, absentes du type généré.
    const wellKnown = appLinks(url.pathname, env as AppLinksEnv);
    if (wellKnown) return wellKnown;
    // Désinscription en un clic des messageries (RFC 8058, en-tête List-Unsubscribe-Post du récap) : un POST sans en-tête Origin,
    // qu'Astro refuserait (checkOrigin). Le bouton de la page poste ici aussi, puis revient sur la page (GET, servie par Astro).
    if (request.method === 'POST' && /^\/[a-z]{2}\/desabonnement\/?$/.test(url.pathname)) {
      return unsubscribe(getDb(env), env.BETTER_AUTH_SECRET, url.searchParams.get('t')).then((ok) =>
        ok && request.headers.get('accept')?.includes('text/html') ? Response.redirect(url.href, 303) : new Response(null, { status: ok ? 200 : 400 }));
    }
    return url.pathname.startsWith('/api/auth/') ? getAuth(env, request.url).handler(request) : handle(request, env, ctx);
  },
  async scheduled(controller, env, ctx) {
    // « 0 4 * * 1 » : lundi 04:00 UTC. Les autres crons (purge des justificatifs…) s'ajoutent ici par expression.
    if (controller.cron === '0 4 * * 1') ctx.waitUntil(markStalePlaceLinks(getDb(env)));
    // « 30 3 * * * » : chaque nuit, justificatifs de revendication et photos des propositions, décidés depuis plus de 90 jours.
    if (controller.cron === '30 3 * * *') { ctx.waitUntil(purgeClaimProofs(getDb(env), env.MEDIA)); ctx.waitUntil(purgeContributionPhotos(getDb(env), env.MEDIA)); }
    // Même passage : les semaines terminées de « King du comptoir » (rien tant que KING_FROM est vide). Attendu : une erreur doit se voir au journal du cron.
    if (controller.cron === '30 3 * * *') await closeKingWeeks(getDb(env), KING_FROM);
    // « 0 7-10 1 * * » : le 1er du mois, quatre passages entre 8 h et midi à Bruxelles. Chaque passage sert un lot de membres
    // pas encore servis ce mois-ci ; quand tout le monde l'est, les suivants n'envoient rien. Attendu (await) : le passage dure tant que le lot n'est pas fini.
    if (controller.cron === '0 7-10 1 * *') await sendMonthlyRecaps(getDb(env), env.BETTER_AUTH_SECRET, env.PUBLIC_SITE_URL);
  },
} satisfies ExportedHandler<Env>;
