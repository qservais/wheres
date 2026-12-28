import type { APIContext, APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { requireUser } from '../../../auth/guards';
import { getDb } from '../../../db/client';
import { ProfileError } from '../../../domain/leaderboard';
import { settingsView } from '../../../domain/me';
import { unblockMember } from '../../../domain/reviews';
import { saveSettings } from '../../../domain/settings';
import { readDevice, saveDevice } from '../../../lib/comme-dhab';
import { memberError, memberJson } from '../../../lib/member-json';
import { checked } from '../../../lib/saisie';

const view = ({ locals, cookies }: APIContext) => memberJson(locals.user, (db, me) => settingsView(db, me, readDevice(cookies, me.id)));

/** GET → mes réglages, ceux du compte et ceux de cet appareil (`device`). */
export const GET: APIRoute = (ctx) => view(ctx);

/**
 * POST formulaire : change ce qui est envoyé, et rien d'autre (la page Paramètres, elle, envoie des sections entières). Rend les réglages relus.
 * `handle`, `publicName` (vide efface), `lang` ; cases « on » ou « off » : `emailRecap`, `visitQuestions`, `profilePublic`, `rankingOptIn`, `friendsHideVisits`,
 * et sur l'appareil `dhab`, `manies`, `pres` ; `since` = « zero » ou « tout » ; `unblock` = id d'un membre bloqué.
 */
export const POST: APIRoute = async (ctx) => {
  const me = requireUser(ctx);
  const form = await ctx.request.formData().catch(() => null);
  if (!form) return memberError(400, 'Formulaire invalide');
  const text = (k: string) => (form.has(k) ? String(form.get(k)) : undefined), on = (k: string) => checked(form, k), handle = text('handle'), unblock = text('unblock');
  const db = getDb(env);
  try {
    await saveSettings(db, me.id, {
      handle: handle === undefined ? undefined : handle || null, publicName: text('publicName'), lang: text('lang'), emailRecap: on('emailRecap'), visitQuestions: on('visitQuestions'),
      profilePublic: on('profilePublic'), rankingOptIn: on('rankingOptIn'), friendsHideVisits: on('friendsHideVisits'),
    });
  } catch (e) {
    if (!(e instanceof ProfileError)) throw e;
    return memberError(e.status, e.message);
  }
  if (unblock) await unblockMember(db, me.id, unblock);
  saveDevice(ctx.cookies, ctx.url, me.id, { dhab: on('dhab'), manies: on('manies'), pres: on('pres'), since: text('since') });
  return view(ctx);
};
