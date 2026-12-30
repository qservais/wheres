// Espace propriétaire : ce que lisent la page du site et l'app. Le droit se vérifie avant (requireCafeManager) ; ici, seulement la lecture.
import { and, asc, eq, gte } from 'drizzle-orm';
import type { SessionUser } from '../auth/auth';
import type { Db } from '../db/client';
import { cafes, cities, countries, editRequests, openingExceptions, openingHours } from '../db/schema';
import { civilDay } from '../lib/offers';
import { jourDuCafe } from './cafes';
import { CLAIM_LABEL, claimsOf, isActiveManager, managedCafes, officialDomain, openClaims, pendingClaim, seenHours, seenInfos } from './claims';
import { listReviews } from './reviews';

export async function loadOwned(db: Db, cafeId: string, today?: string) {
  today ??= await jourDuCafe(db, cafeId);
  const [cafe, hours, exceptions, pending, reviews] = await Promise.all([
    db.select({ id: cafes.id, slug: cafes.slug, name: cafes.name, address: cafes.address, website: cafes.website, phone: cafes.phone, instagram: cafes.instagram, facebook: cafes.facebook, ville: cities.slug, pays: countries.slug })
      .from(cafes).innerJoin(cities, eq(cities.id, cafes.cityId)).innerJoin(countries, eq(countries.id, cities.countryId)).where(eq(cafes.id, cafeId)).get(),
    db.select().from(openingHours).where(eq(openingHours.cafeId, cafeId)).orderBy(asc(openingHours.opens)),
    db.select().from(openingExceptions).where(and(eq(openingExceptions.cafeId, cafeId), gte(openingExceptions.date, today))).orderBy(asc(openingExceptions.date)),
    db.select({ field: editRequests.field, newValue: editRequests.newValue }).from(editRequests).where(and(eq(editRequests.cafeId, cafeId), eq(editRequests.status, 'pending'))),
    listReviews(db, cafeId, 30),
  ]);
  return cafe ? { cafe, hours, exceptions, pending, reviews, seen: { infos: seenInfos(cafe), hours: seenHours(hours) } } : null;
}

/** GET /api/owner/ : mes cafés en gestion et mes demandes encore ouvertes ou refusées. */
export async function ownerHome(db: Db, me: SessionUser) {
  const [managed, claims] = await Promise.all([managedCafes(db, me.id), claimsOf(db, me.id)]);
  return {
    cafes: managed.map(({ id, name, address }) => ({ id, name, address })),
    claims: openClaims(claims).map((c) => ({ id: c.id, cafeId: c.cafeId, cafeName: c.cafeName, sentOn: civilDay(c.createdAt), status: c.status, statusLabel: CLAIM_LABEL[c.status] })),
  };
}

/** GET /api/owner/{cafe}/ : la fiche à gérer. null : café disparu. */
export async function ownerView(db: Db, cafeId: string) {
  const o = await loadOwned(db, cafeId);
  if (!o) return null;
  const { ville, pays, slug, ...facts } = o.cafe, waiting = (f: string) => o.pending.find((p) => p.field === f)?.newValue ?? null;
  return {
    cafe: { ...facts, url: `/fr/${pays}/${ville}/${slug}/` },
    pending: { name: waiting('name'), address: waiting('address'), photos: o.pending.filter((p) => p.field === 'photo').length },
    hours: o.hours.map(({ weekday, opens, closes }) => ({ weekday, opens, closes })),
    exceptions: o.exceptions.map(({ date, closed, opens, closes, note }) => ({ date, closed, opens, closes, note })),
    seen: o.seen,
    reviews: o.reviews.map(({ id, author, body, reply }) => ({ id, author, body, reply: reply?.body ?? null })),
  };
}

/** GET /api/claims/?cafeId= : où en est ma demande sur cette fiche. Le code à publier ne sort que pour qui l'a demandé. */
export async function claimView(db: Db, me: SessionUser, cafe: { id: string; name: string; website: string | null }) {
  const [manager, pending] = await Promise.all([isActiveManager(db, me.id, cafe.id), pendingClaim(db, me.id, cafe.id)]);
  return {
    cafe: { id: cafe.id, name: cafe.name }, domain: officialDomain(cafe.website), email: me.email, state: manager ? 'manager' : pending ? 'pending' : 'none',
    claim: !manager && pending ? { id: pending.id, proEmail: pending.proEmail, proofType: pending.proofType, challengeToken: pending.challengeToken, sentOn: civilDay(pending.createdAt) } : null,
  };
}
