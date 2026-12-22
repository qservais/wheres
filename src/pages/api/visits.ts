import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { safeNext } from '../../auth/auth';
import { requireUser } from '../../auth/guards';
import { and, count, countDistinct, eq } from 'drizzle-orm';
import { getDb } from '../../db/client';
import { cafes, cities, visits } from '../../db/schema';
import { evaluateBadges } from '../../domain/badges';
import { awardCrown } from '../../domain/leaderboard';
import { nextGoal, plural } from '../../domain/passport';
import { evaluateSecrets } from '../../domain/secret-stickers';
import { loadQuest } from '../../domain/quests';
import { loadStreak } from '../../domain/streak';
import { addVisit, NOTE_MAX, NotFoundError, type Position, sniffPhoto, storeVisitPhoto } from '../../domain/collection';

const DAY = /^\d{4}-\d{2}-\d{2}$/;
const num = (v: FormDataEntryValue | null) => (v === null || v === '' ? NaN : Number(v));

/**
 * POST multipart : cafeId, visitedOn, note?, photo?, lat/lon/accuracy? (lecture ponctuelle, jamais stockée ni loggée), next?.
 * Réponse JSON (Accept: application/json) sans note privée : { visit, newBadges, woffees, confirmed, next, week }, sinon 303 vers `next?visite=…&woffees=…&timbres=…` (timbres : nouveaux badges, séparés par des virgules).
 */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  const form = await ctx.request.formData().catch(() => null);
  if (!form) return new Response('Formulaire invalide', { status: 400 });

  const cafeId = String(form.get('cafeId') ?? '');
  const today = new Date().toLocaleDateString('en-CA', { timeZone: 'Europe/Brussels' }); // visited_on : jour civil de Bruxelles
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
  const crown = visit.confirmation === 'confirmed' ? await awardCrown(db, cafeId) : null;
  // Secrets : seules les visites confirmées comptent ; le Jackpot est déjà évalué par evaluateBadges. Nombre seul, jamais les noms.
  const secrets = visit.confirmation === 'confirmed' ? (await evaluateSecrets(db, user.id)).length : 0;

  const confirmed = visit.confirmation === 'confirmed';
  // Série et quête de la semaine : seule une visite confirmée les fait avancer et verse leurs primes.
  const [streak, quest] = await Promise.all([loadStreak(db, user.id, new Date(), { award: confirmed }), loadQuest(db, user.id, new Date(), { award: confirmed })]);
  // woffees = gagnés par cette requête (visite + badges + couronne du comptoir + primes de série et de quête) ; confirmed = compte au classement.
  const woffees = visit.woffees + badges.woffees + (crown?.userId === user.id ? crown.woffees : 0) + streak.woffees + (quest?.woffees ?? 0);
  if (ctx.request.headers.get('accept')?.includes('application/json')) {
    // Récap après confirmation serveur : « café n° N », nouveau café ou nouveau passage, nouveau timbre de ville (premier café de la ville).
    const at = await db.select({ cityId: cafes.cityId }).from(cafes).where(eq(cafes.id, cafeId)).get();
    const [next, all, here, city] = await Promise.all([
      nextGoal(db, 'fr', badges), // recalculé après la visite
      db.select({ n: countDistinct(visits.cafeId) }).from(visits).where(eq(visits.userId, user.id)).get(),
      db.select({ n: count() }).from(visits).where(and(eq(visits.userId, user.id), eq(visits.cafeId, cafeId))).get(),
      db.select({ n: countDistinct(visits.cafeId), name: cities.nameFr }).from(visits).innerJoin(cafes, eq(cafes.id, visits.cafeId)).innerJoin(cities, eq(cities.id, cafes.cityId))
        .where(and(eq(visits.userId, user.id), eq(cafes.cityId, at?.cityId ?? ''))).groupBy(cities.id).get(),
    ]);
    const newCafe = (here?.n ?? 0) === 1;
    // Lignes « Cette semaine » du récap : à la première visite confirmée de la semaine, puis les primes de série et de quête si elles tombent.
    const week: string[] = [];
    if (confirmed && streak.thisWeek === 1) week.push(`Semaine validée, série de ${plural(streak.current, 'semaine', 'semaines')}.`);
    if (confirmed && streak.thisWeek === 1 && streak.joker) week.push('Joker utilisé, ta série continue.');
    if (streak.woffees) week.push(`Prime de série\u00a0: +${streak.woffees} woffees.`);
    if (quest?.woffees) week.push(`Quête de la semaine réussie\u00a0: +${quest.woffees} woffees.`);
    return Response.json({
      visit: { id: visit.id, cafeId: visit.cafeId, visitedOn: visit.visitedOn, confirmation: visit.confirmation }, newBadges: badges.newly, woffees, confirmed, secrets,
      recap: { cafeNo: all?.n ?? 0, newCafe, visitsHere: here?.n ?? 0, newCity: newCafe && city?.n === 1 ? city.name : null },
      next, week,
    });
  }
  const next = new URL(safeNext(String(form.get('next') ?? ''), '/fr/passport/'), ctx.url);
  next.searchParams.set('visite', visit.confirmation);
  next.searchParams.set('woffees', String(woffees));
  if (badges.newly.length) next.searchParams.set('timbres', badges.newly.join(','));
  return ctx.redirect(next.pathname + next.search, 303);
};
