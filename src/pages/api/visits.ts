import type { APIRoute } from 'astro';
import { env } from 'cloudflare:workers';
import { and, desc, eq, isNull, max } from 'drizzle-orm';
import { safeNext } from '../../auth/auth';
import { requireUser } from '../../auth/guards';
import { getDb } from '../../db/client';
import { visits } from '../../db/schema';
import { evaluateBadges } from '../../domain/badges';
import { jourDuCafe } from '../../domain/cafes';
import { offerQuestion } from '../../domain/contributions';
import { awardCrown } from '../../domain/leaderboard';
import { evaluateSecrets } from '../../domain/secret-stickers';
import { newStickersView } from '../../domain/me';
import { loadQuest } from '../../domain/quests';
import { loadStreak } from '../../domain/streak';
import { type TicketStatus, visitTicket } from '../../domain/ticket';
import { rateLimiter, tooMany } from '../../lib/voter';
import { addVisit, isPosition, NOTE_MAX, NotFoundError, type Position, sniffPhoto, storeVisitPhoto } from '../../domain/collection';

const limited = rateLimiter(20);
const DAY = /^\d{4}-\d{2}-\d{2}$/;
const num = (v: FormDataEntryValue | null) => (v === null || v === '' ? NaN : Number(v));

/**
 * GET ?cafeId= → { signedIn, today, visits } : le passage du jour du membre dans ce café, et son nombre de passages. Sans session : rien, sans redirection.
 * Les apps natives s'en servent pour dire « Tamponné » et pour vérifier un tampon dont la réponse s'est perdue. Ni note, ni photo, ni position.
 */
async function dayState(userId: string | undefined, cafeId: string) {
  const headers = { 'cache-control': 'private, no-store' };
  if (!userId) return Response.json({ signedIn: false, today: null, visits: 0 }, { headers });
  const db = getDb(env);
  const [day, rows] = await Promise.all([jourDuCafe(db, cafeId), db.select({ id: visits.id, on: visits.visitedOn, confirmation: visits.confirmation, confirmedAt: visits.confirmedAt, retro: visits.retro })
    .from(visits).where(and(eq(visits.userId, userId), eq(visits.cafeId, cafeId)))]);
  const t = rows.find((r) => r.on === day && !r.retro); // un souvenir sans date porte le jour de sa saisie : ce n'est pas un passage d'aujourd'hui
  return Response.json({ signedIn: true, today: t ? { id: t.id, confirmation: t.confirmation, confirmedAt: t.confirmedAt ? +t.confirmedAt : null } : null, visits: rows.length }, { headers });
}

/** GET : les trois derniers cafés visités par le membre, du plus récent au plus ancien, souvenirs exclus (feuille « Où es-tu ? »). Des identifiants seulement : ni date, ni note. */
export const GET: APIRoute = async (ctx) => {
  const cafeId = ctx.url.searchParams.get('cafeId');
  if (cafeId) return dayState(ctx.locals.user?.id, cafeId);
  const user = requireUser(ctx);
  const rows = await getDb(env).select({ id: visits.cafeId }).from(visits).where(and(eq(visits.userId, user.id), isNull(visits.retro))) // un souvenir sans date porte le jour de sa saisie : il ne dit pas où l'on va
    .groupBy(visits.cafeId).orderBy(desc(max(visits.visitedOn)), desc(max(visits.createdAt))).limit(3);
  return Response.json({ cafes: rows.map((r) => r.id) }, { headers: { 'cache-control': 'private, no-store' } });
};

/**
 * POST multipart : cafeId, visitedOn (jour civil de la ville du café ; vide : le sien aujourd'hui), note?, photo?, lat/lon/accuracy? (lecture ponctuelle, jamais stockée ni loggée), next?.
 * Un second tampon confirmé sur place le même jour, au moins 2 h après le premier, n'ajoute pas de visite : il donne le sticker « Rebonjour ! » (newBadges), une fois.
 * Réponse JSON (Accept: application/json) sans note privée : { visit, back, newBadges, stickers, woffees, confirmed, secrets, ticket } (stickers : newBadges nommés et dessinés, sans les secrets ; back : ce geste est un retour confirmé, que le sticker soit nouveau ou déjà gagné), sinon 303 vers
 * `next?visite=<état>&ticket=<début>-<fin>-<visite>&timbres=…#ticket` (ticket : fenêtre des écritures du journal à montrer, puis la visite ; timbres : nouveaux badges, séparés par des virgules).
 */
export const POST: APIRoute = async (ctx) => {
  const user = requireUser(ctx);
  if (limited(user.id)) return tooMany();
  const form = await ctx.request.formData().catch(() => null);
  if (!form) return new Response('Formulaire invalide', { status: 400 });

  const db = getDb(env), cafeId = String(form.get('cafeId') ?? '');
  const today = await jourDuCafe(db, cafeId); // le jour civil de la ville du café : à Tokyo, un tampon du matin porte la date de Tokyo
  const visitedOn = String(form.get('visitedOn') || today);
  if (!cafeId || !DAY.test(visitedOn) || visitedOn > today || visitedOn < '2000-01-01' || Number.isNaN(Date.parse(visitedOn))) {
    return new Response('Date ou café invalide', { status: 422 });
  }
  const note = String(form.get('note') ?? '');
  if (note.length > NOTE_MAX) return new Response('Note trop longue', { status: 422 });

  const photo = form.get('photo');
  let photoR2Key: string | null = null;
  if (photo instanceof File && photo.size > 0) {
    const type = await sniffPhoto(photo);
    if (!type) return new Response('Photo refusée : 8 Mo maximum, JPEG, PNG, WebP ou HEIC.', { status: 422 });
    photoR2Key = await storeVisitPhoto(env.MEDIA, user.id, photo, type);
  }

  const lat = num(form.get('lat')), lon = num(form.get('lon')), accuracy = num(form.get('accuracy'));
  const read: Position | null = isPosition({ lat, lon, accuracy }) ? { lat, lon, accuracy } : null;
  // Un tampon constate un passage du jour : la position d'aujourd'hui ne prouve rien pour une autre date.
  const position = visitedOn === today ? read : null;

  const from = new Date();
  let visit;
  try {
    visit = await addVisit(db, user.id, { cafeId, visitedOn, notePrivate: note, photoR2Key, position });
  } catch (e) {
    if (photoR2Key) await env.MEDIA.delete(photoR2Key);
    if (e instanceof NotFoundError) return new Response('Café introuvable', { status: 404 });
    throw e;
  }
  if (visit.replacedPhoto) await env.MEDIA.delete(visit.replacedPhoto).catch(() => {}); // au pire un fichier privé orphelin, jamais une visite refusée
  const badges = await evaluateBadges(db, user.id, new Date(), { back: visit.back });
  const crown = visit.confirmation === 'confirmed' ? await awardCrown(db, cafeId) : null;
  // Secrets : seules les visites confirmées comptent ; le Jackpot est déjà évalué par evaluateBadges. Nombre seul, jamais les noms.
  const secrets = visit.confirmation === 'confirmed' ? (await evaluateSecrets(db, user.id)).length : 0;

  const confirmed = visit.confirmation === 'confirmed';
  // Série et quête de la semaine : seule une visite confirmée les fait avancer et verse leurs primes.
  const [streak, quest] = await Promise.all([loadStreak(db, user.id, new Date(), { award: confirmed }), loadQuest(db, user.id, new Date(), { award: confirmed })]);
  // woffees = gagnés par cette requête (visite + badges + couronne du comptoir + primes de série et de quête) ; confirmed = compte au classement.
  const woffees = visit.woffees + badges.woffees + (crown?.userId === user.id ? crown.woffees : 0) + streak.woffees + (quest?.woffees ?? 0);
  // Question facultative, une fois de temps en temps. La visite est déjà enregistrée : une panne ici ne change rien pour le membre.
  if (confirmed) await offerQuestion(db, user.id, { id: visit.id, cafeId, visitedOn: visit.visitedOn }).catch((e) => console.error('[eclaireurs] question :', e instanceof Error ? e.message : e));
  // Ticket de tampon : relu dans le journal des woffees, borné par le début et la fin de cette requête.
  const status: TicketStatus = confirmed ? 'confirmed' : read && (!position || visit.cafeStatus === 'closed') ? 'past' : position ? 'far' : 'declared';
  const to = new Date();
  if (ctx.request.headers.get('accept')?.includes('application/json')) {
    const t = await visitTicket(db, user.id, cafeId, from, to, 'fr', visit.id, { ev: badges, streak, quest });
    return Response.json({
      // confirmedAt : l'heure du premier tampon du jour, d'où la fiche compte les 2 h de « Rebonjour ! ».
      visit: { id: visit.id, cafeId: visit.cafeId, visitedOn: visit.visitedOn, confirmation: visit.confirmation, confirmedAt: visit.confirmedAt ? +visit.confirmedAt : null }, back: visit.back, newBadges: badges.newly, woffees, confirmed, secrets,
      // Les mêmes que newBadges, nommés et dessinés ; les secrets n'y sont jamais, ils ont leur propre registre.
      stickers: await newStickersView(db, user.id, badges.newly),
      // La note privée ne sort que dans le ticket rendu par le serveur.
      ticket: { status, ...t, visit: t.visit && { id: t.visit.id, drink: t.visit.drink } },
    });
  }
  const next = new URL(safeNext(String(form.get('next') ?? ''), '/fr/passport/'), ctx.url);
  next.searchParams.set('visite', status);
  next.searchParams.set('ticket', `${+from}-${+to}-${visit.id}`);
  if (badges.newly.length) next.searchParams.set('timbres', badges.newly.join(','));
  return ctx.redirect(`${next.pathname}${next.search}#ticket`, 303);
};
