// Point d'entrée Worker : le fetch reste celui d'Astro, on ajoute le handler `scheduled` (crons de wrangler.jsonc).
import { handle } from '@astrojs/cloudflare/handler';
import { getDb } from './db/client';
import { purgeClaimProofs } from './domain/claims';
import { markStalePlaceLinks } from './providers/place-provider';

export default {
  fetch: handle,
  async scheduled(controller, env, ctx) {
    // « 0 4 * * 1 » : lundi 04:00 UTC. Les autres crons (purge des justificatifs…) s'ajoutent ici par expression.
    if (controller.cron === '0 4 * * 1') ctx.waitUntil(markStalePlaceLinks(getDb(env)));
    // « 30 3 * * * » : chaque nuit, justificatifs de revendication décidés depuis plus de 90 jours.
    if (controller.cron === '30 3 * * *') ctx.waitUntil(purgeClaimProofs(getDb(env), env.MEDIA));
  },
} satisfies ExportedHandler<Env>;
