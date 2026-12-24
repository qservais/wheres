import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { safeNext } from '../../../auth/auth';
import { requireUser } from '../../../auth/guards';
import { getDb } from '../../../db/client';
import { ANSWERS, answerQuestion } from '../../../domain/contributions';

/** Réponse à la question d'un ticket : visite, reponse (yes, no, unknown, skip). Première réponse gardée ; la rejouer ne change rien. */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  const form = await ctx.request.formData().catch(() => null);
  const answer = String(form?.get('reponse') ?? '') as (typeof ANSWERS)[number];
  if (!form || !ANSWERS.includes(answer)) return new Response('Réponse invalide', { status: 422 });
  const row = await answerQuestion(getDb(env), user.id, String(form.get('visite') ?? ''), answer);
  if (ctx.request.headers.get('accept')?.includes('application/json')) return Response.json({ ok: true });
  if (row?.field === 'hours' && answer === 'no') return ctx.redirect(`/fr/contribuer/?cafe=${row.cafeId}&type=hours`, 303);
  return ctx.redirect(safeNext(String(form.get('next') ?? ''), '/fr/passport/'), 303);
};
