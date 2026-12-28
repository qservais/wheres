// Décisions de la rédaction. Même moteur que scripts/ops/contributions.ts ; au journal, l'auteur est le compte connecté.
import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { confirmUrl, requireAdmin, recentLogin } from '../../../auth/guards';
import { getDb } from '../../../db/client';
import { OpsError } from '../../../domain/cafe-ops';
import { acceptContribution, closeContribution, closeTwins, reopenContribution, reviewContribution, undoContribution } from '../../../domain/contribution-review';
import { queueView } from '../../../domain/gestion-view';
import { CONTRIBUTIONS_PATH, FLASH, type Flash, frDates } from '../../../lib/gestion';
import { memberError, memberJson, wantsJson } from '../../../lib/member-json';

/** La file, pour l'app. Mêmes filtres que la page : statut, type, ville, cafe. */
export const GET: APIRoute = (ctx) => memberJson(requireAdmin(ctx), (db) => queueView(db, ctx.url.searchParams));

/** POST : id, action (accept, correct, refuse, duplicate, review, reopen, undo), source, raison, gerant=oui, de, avec[] et les champs corrigés. JSON : { message }, ou { error } 403 (connexion de plus de 24 h) et 422. */
export const POST: APIRoute = async (ctx) => {
  const { id: actor } = requireAdmin(ctx);
  const form = await ctx.request.formData().catch(() => null);
  const get = (k: string, n = 500) => String(form?.get(k) ?? '').trim().slice(0, n) || undefined;
  const id = get('id', 40), action = get('action');
  if (!form || !id || !/^\w+$/.test(id)) return new Response('Formulaire invalide', { status: 400 });
  const page = `${CONTRIBUTIONS_PATH}${id}/`;
  if (!recentLogin(ctx.locals)) return wantsJson(ctx.request) ? memberError(403, 'confirmer', { message: 'Ta connexion date de plus de 24 h. Reconnecte-toi avant de décider.' }) : ctx.redirect(confirmUrl(page), 303);

  const db = getDb(env), now = new Date(), reason = get('raison'), twins = [...new Set(form.getAll('avec').map(String))];
  const run = async (): Promise<string> => {
    switch (action) {
      case 'accept': case 'correct': {
        await acceptContribution(db, env.MEDIA, id, { source: get('source'), reason, managerOk: form.get('gerant') === 'oui', form: action === 'correct' ? form : undefined }, true, now, actor);
        return `Validé.${left(await closeTwins(db, id, twins, 'duplicate', undefined, actor))}`;
      }
      case 'refuse':
        await closeContribution(db, id, 'refused', { reason }, true, now, actor);
        return `Refusé. Le membre lira ta raison.${left(await closeTwins(db, id, twins, 'refused', reason, actor))}`;
      case 'duplicate': await closeContribution(db, id, 'duplicate', { of: get('de', 40) }, true, now, actor); return 'Regroupé avec la proposition gardée.';
      case 'review': await reviewContribution(db, id, true, now, actor); return 'La comparaison repart de la fiche actuelle.';
      case 'reopen': await reopenContribution(db, id, now, actor); return 'De retour dans la file.';
      case 'undo': await undoContribution(db, env.MEDIA, id, { reason, managerOk: form.get('gerant') === 'oui' }, true, now, actor); return 'Annulé. La fiche a repris sa valeur d’avant.';
      default: throw new OpsError('Action inconnue.');
    }
  };
  let flash: Flash;
  try { flash = { ok: true, text: await run() }; } catch (e) {
    if (!(e instanceof OpsError)) throw e;
    flash = { ok: false, text: frDates(e.web) };
  }
  if (wantsJson(ctx.request)) return flash.ok ? Response.json({ message: flash.text }) : memberError(422, flash.text);
  ctx.cookies.set(FLASH, flash, { path: CONTRIBUTIONS_PATH, maxAge: 60, httpOnly: true, secure: true, sameSite: 'lax' });
  return ctx.redirect(page, 303);
};
const left = (n: number) => (n ? ` ${n} signalement${n > 1 ? 's' : ''} à revoir : ${n > 1 ? 'ils n’ont' : 'il n’a'} pas pu être regroupé${n > 1 ? 's' : ''}.` : '');
