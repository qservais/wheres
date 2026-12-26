import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { safeNext } from '../../../../auth/auth';
import { requireUser } from '../../../../auth/guards';
import { getDb } from '../../../../db/client';
import { completeVisit, NOTE_MAX, NotFoundError, sniffPhoto, storeVisitPhoto } from '../../../../domain/collection';
import { rateLimiter, tooMany } from '../../../../lib/voter';

const limited = rateLimiter(20);

/**
 * POST multipart (note?, photo?, vue?, next?) : complète un passage après coup, depuis le ticket de tampon. Note et photo restent privées.
 * Un champ vide ne change rien, sauf une note que le formulaire montrait (vue=1) et que le membre a vidée ; une photo remplace la précédente. JSON { ok } ou 303 vers `next`. Aucun woffee.
 */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  if (limited(user.id)) return tooMany();
  const form = await ctx.request.formData().catch(() => null);
  if (!form) return new Response('Formulaire invalide', { status: 400 });
  const note = String(form.get('note') ?? '');
  if (note.length > NOTE_MAX) return new Response('Note trop longue', { status: 422 });

  const photo = form.get('photo');
  let photoR2Key: string | null = null;
  if (photo instanceof File && photo.size > 0) {
    const type = await sniffPhoto(photo);
    if (!type) return new Response('Photo refusée : 8 Mo maximum, JPEG, PNG, WebP ou HEIC.', { status: 422 });
    photoR2Key = await storeVisitPhoto(env.MEDIA, user.id, photo, type);
  }
  try {
    const { replacedPhoto } = await completeVisit(getDb(env), user.id, ctx.params.id ?? '', { notePrivate: note, photoR2Key, eraseNote: form.get('vue') === '1' && form.has('note') });
    if (replacedPhoto) await env.MEDIA.delete(replacedPhoto).catch(() => {}); // au pire un fichier privé orphelin
  } catch (e) {
    if (photoR2Key) await env.MEDIA.delete(photoR2Key);
    if (e instanceof NotFoundError) return new Response('Visite introuvable', { status: 404 });
    throw e;
  }
  if (ctx.request.headers.get('accept')?.includes('application/json')) return Response.json({ ok: true });
  const next = safeNext(String(form.get('next') ?? ''), '/fr/passport/journal/');
  return ctx.redirect(note.trim() || photoR2Key || form.get('vue') === '1' ? next : next.replace('&note=ok', ''), 303); // rien d'envoyé : pas de « Enregistré »
};
