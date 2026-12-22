// Point d'entrée Worker : le fetch reste celui d'Astro, on ajoute le handler `scheduled` (crons de wrangler.jsonc).
import { handle } from '@astrojs/cloudflare/handler';
import { getAuth } from './auth/auth';
import { getDb } from './db/client';
import { appLinks, type AppLinksEnv } from './lib/app-links';
import { purgeClaimProofs } from './domain/claims';
import { markStalePlaceLinks } from './providers/place-provider';

export default {
  // Better Auth sert ses chemins sans barre finale (/api/auth/callback/google est déclaré ainsi chez Google) :
  // on les lui passe avant le routage Astro (trailingSlash: 'always').
  fetch: (request, env, ctx) => {
    const url = new URL(request.url);
    // www → domaine nu (une seule URL canonique).
    if (url.hostname === 'www.wheres.coffee') { url.hostname = 'wheres.coffee'; return Response.redirect(url.toString(), 301); }
    // Liens universels : chemins sans barre finale, eux aussi servis avant Astro. Variables optionnelles, absentes du type généré.
    const wellKnown = appLinks(url.pathname, env as AppLinksEnv);
    if (wellKnown) return wellKnown;
    return url.pathname.startsWith('/api/auth/') ? getAuth(env, request.url).handler(request) : handle(request, env, ctx);
  },
  async scheduled(controller, env, ctx) {
    // « 0 4 * * 1 » : lundi 04:00 UTC. Les autres crons (purge des justificatifs…) s'ajoutent ici par expression.
    if (controller.cron === '0 4 * * 1') ctx.waitUntil(markStalePlaceLinks(getDb(env)));
    // « 30 3 * * * » : chaque nuit, justificatifs de revendication décidés depuis plus de 90 jours.
    if (controller.cron === '30 3 * * *') ctx.waitUntil(purgeClaimProofs(getDb(env), env.MEDIA));
  },
} satisfies ExportedHandler<Env>;
