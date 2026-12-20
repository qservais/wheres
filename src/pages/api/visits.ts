import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { safeNext } from '../../auth/auth';
import { requireUser } from '../../auth/guards';
import { getDb } from '../../db/client';
import { evaluateBadges } from '../../domain/badges';
import { addVisit, NOTE_MAX, NotFoundError, type Position, sniffPhoto, storeVisitPhoto } from '../../domain/collection';

const DAY = /^\d{4}-\d{2}-\d{2}$/;
const num = (v: FormDataEntryValue | null) => (v === null || v === '' ? NaN : Number(v));

/**
 * POST multipart : cafeId, visitedOn, note?, photo?, lat/lon/accuracy? (lecture ponctuelle, jamais stockée ni loggée), next?.
 * Réponse JSON (Accept: application/json) sans note privée, sinon 303 vers `next?visite=…`.
 */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  const form = await ctx.request.formData().catch(() => null);
  if (!form) return new Response('Formulaire invalide', { status: 400 });

  const cafeId = String(form.get('cafeId') ?? '');
  const today = new Date().toISOString().slice(0, 10);
  const maxDay = new Date(Date.now() + 86_400_000).toISOString().slice(0, 10); // fuseaux en avance sur UTC
  const visitedOn = String(form.get('visitedOn') || today);
  if (!cafeId || !DAY.test(visitedOn) || visitedOn > maxDay || visitedOn < '2000-01-01' || Number.isNaN(Date.parse(visitedOn))) {
    return new Response('Date ou café invalide', { status: 422 });
  }
  const note = String(form.get('note') ?? '');
  if (note.length > NOTE_MAX) return new Response('Note trop longue', { status: 422 });

  const db = getDb(env);
  const photo = form.get('photo');
  let photoR2Key: string | null = null;
  if (photo instanceof File && photo.size > 0) {
    const type = await sniffPhoto(photo);
    if (!type) return new Response('Photo refusée : 8 Mo maximum, JPEG, PNG, WebP ou HEIC.', { status: 422 });
    photoR2Key = await storeVisitPhoto(env.MEDIA, user.id, photo, type);
  }

  const lat = num(form.get('lat')), lon = num(form.get('lon')), accuracy = num(form.get('accuracy'));
  const position: Position | null = [lat, lon, accuracy].every(Number.isFinite) ? { lat, lon, accuracy } : null;

  let visit;
  try {
    visit = await addVisit(db, user.id, { cafeId, visitedOn, notePrivate: note, photoR2Key, position });
  } catch (e) {
    if (photoR2Key) await env.MEDIA.delete(photoR2Key);
    if (e instanceof NotFoundError) return new Response('Café introuvable', { status: 404 });
    throw e;
  }
  const badges = await evaluateBadges(db, user.id);

  if (ctx.request.headers.get('accept')?.includes('application/json')) {
    return Response.json({ visit: { id: visit.id, cafeId: visit.cafeId, visitedOn: visit.visitedOn, confirmation: visit.confirmation }, newBadges: badges.newly });
  }
  const next = new URL(safeNext(String(form.get('next') ?? ''), '/fr/passport/'), ctx.url);
  next.searchParams.set('visite', visit.confirmation);
  return ctx.redirect(next.pathname + next.search, 303);
};
