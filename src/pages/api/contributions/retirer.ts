import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { requireUser } from '../../../auth/guards';
import { getDb } from '../../../db/client';
import { withdrawContribution } from '../../../domain/contributions';
import { memberError, wantsJson } from '../../../lib/member-json';

/** Le membre retire une proposition encore ouverte (`id`). JSON { withdrawn: true }, ou 409 { error } si elle est déjà tranchée ou pas à lui ; sinon 303. */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  const form = await ctx.request.formData().catch(() => null);
  const ok = await withdrawContribution(getDb(env), env.MEDIA, user.id, String(form?.get('id') ?? ''));
  if (wantsJson(ctx.request)) return ok ? Response.json({ withdrawn: true }) : memberError(409, 'Cette proposition ne peut plus être retirée.');
  return ctx.redirect(`/fr/profil/contributions/${ok ? '?retrait=ok' : ''}`, 303);
};
