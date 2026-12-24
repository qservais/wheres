import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { requireUser } from '../../../auth/guards';
import { getDb } from '../../../db/client';
import { withdrawContribution } from '../../../domain/contributions';

/** Le membre retire une proposition encore ouverte. */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  const form = await ctx.request.formData().catch(() => null);
  const ok = await withdrawContribution(getDb(env), env.MEDIA, user.id, String(form?.get('id') ?? ''));
  return ctx.redirect(`/fr/profil/contributions/${ok ? '?retrait=ok' : ''}`, 303);
};
