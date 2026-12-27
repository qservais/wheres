// Ticket de tampon : ce qu'une visite vient de rapporter, relu dans le journal des woffees (jamais recalculé), puis la suite :
// contexte tiré des visites du membre, série, quête, objectif suivant, invitation à donner son avis. Lecture seule.
// Rien ici ne nomme ni ne suggère un sticker secret : ils ne rapportent pas de woffees, donc n'ont pas de ligne.
import { and, count, countDistinct, eq, gte, lte } from 'drizzle-orm';
import type { Db } from '../db/client';
import { cafes, cities, visits, woffeeLedger } from '../db/schema';
import { type BadgeEvaluation, evaluateBadges } from './badges';
import { questionFor } from './contributions';
import { firstAmongFriends } from './friends';
import { nextGoal, plural } from './passport';
import { loadQuest } from './quests';
import { myReview } from './reviews';
import { myRedemptions } from './shop';
import { loadStreak } from './streak';
import { WOFFEE_RULES } from './woffees';
import { stickerName } from '../lib/sticker-collection';
import { bonState } from '../lib/offers';
import { REBONJOUR } from '../lib/rebonjour';

/** confirmed : présence confirmée ; declared : ajoutée au carnet ; far : position lue mais trop loin ou trop imprécise ;
 * past : position lue pour un autre jour, ou dans un café fermé pour de bon, donc sans tampon possible. */
export type TicketStatus = 'confirmed' | 'declared' | 'far' | 'past';
/** Fenêtre la plus longue acceptée dans l'URL du ticket (une requête de visite dure quelques secondes). */
export const TICKET_WINDOW_MS = 60_000;

const ordinal = (n: number) => (n === 1 ? '1er' : `${n}e`);

/**
 * Ticket de la visite enregistrée entre `from` et `to` (début et fin de la requête qui l'a créditée).
 * lines : une par écriture du journal dans cette fenêtre, libellé et montant ; total : leur somme.
 * known : ce que l'appelant vient de calculer pour cette visite, repris au lieu d'être recalculé.
 * visitId : la visite que le ticket accompagne (« Qu'as-tu pris ? », et sa note privée pour préremplir le champ : jamais dans une réponse JSON) ; ignorée si elle n'est pas celle du membre dans ce café.
 */
export async function visitTicket(db: Db, userId: string, cafeId: string, from: Date, to: Date, lang: string, visitId?: string,
  known?: { ev: BadgeEvaluation; streak: Awaited<ReturnType<typeof loadStreak>>; quest: Awaited<ReturnType<typeof loadQuest>> }) {
  const at = await db.select({ cityId: cafes.cityId }).from(cafes).where(eq(cafes.id, cafeId)).get();
  const [rows, ev, here, city, streak, quest, review, visit, firstOfFriends, question, bons] = await Promise.all([
    db.select({ amount: woffeeLedger.amount, reason: woffeeLedger.reason, ref: woffeeLedger.ref }).from(woffeeLedger)
      .where(and(eq(woffeeLedger.userId, userId), gte(woffeeLedger.createdAt, from), lte(woffeeLedger.createdAt, to)))
      .orderBy(woffeeLedger.createdAt),
    known?.ev ?? evaluateBadges(db, userId, new Date(), { award: false }),
    db.select({ n: count() }).from(visits).where(and(eq(visits.userId, userId), eq(visits.cafeId, cafeId))).get(),
    db.select({ n: countDistinct(visits.cafeId), name: cities.nameFr }).from(visits).innerJoin(cafes, eq(cafes.id, visits.cafeId)).innerJoin(cities, eq(cities.id, cafes.cityId))
      .where(and(eq(visits.userId, userId), eq(cafes.cityId, at?.cityId ?? ''))).groupBy(cities.id).get(),
    known?.streak ?? loadStreak(db, userId),
    known ? known.quest : loadQuest(db, userId),
    myReview(db, userId, cafeId),
    visitId ? db.select({ id: visits.id, drink: visits.drink, note: visits.notePrivate }).from(visits).where(and(eq(visits.id, visitId), eq(visits.userId, userId), eq(visits.cafeId, cafeId))).get() : undefined,
    firstAmongFriends(db, userId, cafeId, from, to),
    // Module à part : une panne ici ne retient jamais un ticket.
    visitId ? questionFor(db, userId, visitId).catch(() => null) : null,
    myRedemptions(db, userId),
  ]);
  const bon = bons.filter((b) => b.cafeId === cafeId && b.counter && bonState(b) === 'active').at(-1); // le plus ancien : il finit le premier
  const R = WOFFEE_RULES;
  const label = (r: (typeof rows)[number]) =>
    r.reason === 'badge' ? `Sticker ${ev.info[r.ref] ? stickerName(ev.info[r.ref]) : 'obtenu'}`
    : r.reason === 'streak' ? `Série de ${r.ref.slice('streak:'.length)} semaines`
    : r.reason === 'quest' ? 'Quête de la semaine'
    : r.reason === 'crown' ? 'Couronne du comptoir'
    : r.reason === 'visit_upgrade' ? 'Présence confirmée sur place'
    : r.amount === R.firstConfirmedVisit ? 'Nouveau café confirmé sur place'
    : r.amount === R.repeatConfirmedVisit ? 'Retour confirmé sur place' : 'Visite notée';
  const lines = rows.map((r) => ({ label: label(r), amount: r.amount }));
  // Retour le même jour (« Rebonjour ! ») : le ticket est celui du sticker. Aucune visite de plus, donc pas de « Ton Ne passage ici ».
  const back = rows.some((r) => r.reason === 'badge' && r.ref === REBONJOUR);
  const n = here?.n ?? 0;
  const week: string[] = [];
  if (streak.thisWeek > 0) week.push(`Série de ${plural(streak.current, 'semaine', 'semaines')}\u00a0: semaine validée.`);
  if (streak.thisWeek > 0 && streak.joker) week.push('Joker utilisé, ta série continue.');
  if (quest?.done) week.push('Quête de la semaine réussie.');
  return {
    from: +from, to: +to, lines, total: lines.reduce((s, l) => s + l.amount, 0),
    // Lignes de contexte, sans points : un café de plus dans la ville ou un passage de plus ici, puis le premier tampon parmi ses amis.
    back,
    context: back ? [] : [
      ...(n === 1 && city ? [`Ton ${ordinal(city.n)} café à ${city.name}${city.n === 1 ? ', nouvelle ville au passeport' : ''}.`] : n > 1 ? [`Ton ${ordinal(n)} passage ici.`] : []),
      ...(firstOfFriends ? ['Tu es le premier de tes amis à tamponner ici.'] : []),
    ],
    week: back ? [] : week, // la série et la quête ont été dites au premier tampon
    quest: quest && !quest.done ? { label: quest.label, href: quest.href, cta: quest.cta } : null,
    next: await nextGoal(db, lang, ev),
    /** Gain du premier avis, tant que le membre n'en a pas donné sur ce café. */
    review: review ? null : R.firstReview,
    visitsHere: n,
    visit: visit ?? null,
    question,
    /** Bon à code comptoir encore à utiliser dans ce café : le ticket d'un tampon demande s'il vient de servir (personne d'autre ne peut le dire). */
    bon: bon ? { id: bon.id, title: bon.title } : null,
  };
}
export type Ticket = Awaited<ReturnType<typeof visitTicket>>;
