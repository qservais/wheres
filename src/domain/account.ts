// Droits RGPD : export (accès/portabilité) et suppression du compte.
import { and, eq, isNotNull } from 'drizzle-orm';
import type { Db } from '../db/client';
import { account, activityDays, auditLog, businessClaims, cafeLikes, contributionPrompts, counterCrowns, favoriteAdds, favorites, reviewReplies, reviewReports, reviews, session, user, userBadges, userBlocks, visits } from '../db/schema';
import { forgetContributor, myContributions } from './contributions';
import { friendsExport } from './friends';
import { mySecrets } from './secret-stickers';
import { myRedemptions, myStickers } from './shop';
import { ledger } from './woffees';

export async function exportAccount(db: Db, userId: string) {
  const [profile] = await db.select({
    id: user.id, name: user.name, email: user.email, publicName: user.publicName, handle: user.handle, profilePublic: user.profilePublic, rankingOptIn: user.rankingOptIn, friendsHideVisits: user.friendsHideVisits, emailRecap: user.emailRecap, emailRecapSentAt: user.emailRecapSentAt, lang: user.lang, role: user.role, createdAt: user.createdAt,
  }).from(user).where(eq(user.id, userId));
  if (!profile) return null;
  const [favs, vis, badges, claims, woffees, likes, redeemed, myReviews, reports, replies, stickers, secrets, firstAdds, days, blocks, friends, sessions, linked, proposals, questions, crowns] = await Promise.all([
    db.select({ cafeId: favorites.cafeId, createdAt: favorites.createdAt }).from(favorites).where(eq(favorites.userId, userId)),
    db.select({ id: visits.id, cafeId: visits.cafeId, visitedOn: visits.visitedOn, confirmation: visits.confirmation, retro: visits.retro, notePrivate: visits.notePrivate, drink: visits.drink, hasPhoto: isNotNull(visits.photoR2Key), confirmedAt: visits.confirmedAt, createdAt: visits.createdAt }).from(visits).where(eq(visits.userId, userId)),
    db.select({ badgeId: userBadges.badgeId, ruleVersion: userBadges.ruleVersion, awardedAt: userBadges.awardedAt }).from(userBadges).where(eq(userBadges.userId, userId)),
    db.select({ id: businessClaims.id, cafeId: businessClaims.cafeId, role: businessClaims.role, proEmail: businessClaims.proEmail, status: businessClaims.status, createdAt: businessClaims.createdAt }).from(businessClaims).where(eq(businessClaims.userId, userId)),
    ledger(db, userId),
    db.select({ cafeId: cafeLikes.cafeId, createdAt: cafeLikes.createdAt }).from(cafeLikes).where(eq(cafeLikes.voter, `u:${userId}`)),
    myRedemptions(db, userId),
    db.select({ id: reviews.id, cafeId: reviews.cafeId, body: reviews.body, tags: reviews.tags, status: reviews.status, createdAt: reviews.createdAt, updatedAt: reviews.updatedAt }).from(reviews).where(eq(reviews.userId, userId)),
    db.select({ reviewId: reviewReports.reviewId, reason: reviewReports.reason, createdAt: reviewReports.createdAt }).from(reviewReports).where(eq(reviewReports.reporter, `u:${userId}`)),
    db.select({ reviewId: reviewReplies.reviewId, cafeId: reviewReplies.cafeId, body: reviewReplies.body, createdAt: reviewReplies.createdAt }).from(reviewReplies).where(eq(reviewReplies.managerUserId, userId)),
    myStickers(db, userId),
    mySecrets(db, userId),
    db.select({ cafeId: favoriteAdds.cafeId, firstAddedAt: favoriteAdds.firstAddedAt }).from(favoriteAdds).where(eq(favoriteAdds.userId, userId)),
    db.select({ day: activityDays.day }).from(activityDays).where(eq(activityDays.userId, userId)),
    // Seulement les blocages faits par le membre : qui l'a bloqué, lui, ne lui est jamais révélé.
    db.select({ memberId: userBlocks.blockedId, createdAt: userBlocks.createdAt }).from(userBlocks).where(eq(userBlocks.blockerId, userId)),
    friendsExport(db, userId),
    // Appareils connectés et fournisseurs liés : jamais le jeton de session ni ceux du fournisseur.
    db.select({ createdAt: session.createdAt, expiresAt: session.expiresAt, ipAddress: session.ipAddress, userAgent: session.userAgent }).from(session).where(eq(session.userId, userId)),
    db.select({ providerId: account.providerId, createdAt: account.createdAt }).from(account).where(eq(account.userId, userId)),
    myContributions(db, userId, -1),
    db.select({ cafeId: contributionPrompts.cafeId, field: contributionPrompts.field, answer: contributionPrompts.answer, askedAt: contributionPrompts.askedAt }).from(contributionPrompts).where(eq(contributionPrompts.userId, userId)),
    db.select({ cafeId: counterCrowns.cafeId, week: counterCrowns.week, points: counterCrowns.points }).from(counterCrowns).where(eq(counterCrowns.userId, userId)),
  ]);
  // Les likes anonymes (cookie) ne sont rattachés à aucun compte : ils ne peuvent pas figurer ici.
  return { exportedAt: new Date().toISOString(), profile, favorites: favs, visits: vis, badges, claims, woffees, likes, redemptions: redeemed, reviews: myReviews, reviewReports: reports, reviewReplies: replies, stickerPurchases: stickers,
    secretStickers: secrets, favoriteFirstAdds: firstAdds, activityDays: days.map((d) => d.day), blockedMembers: blocks, ...friends, sessions, linkedAccounts: linked, contributions: proposals, visitQuestions: questions, counterCrowns: crowns };
}

/** Supprime le compte et ses données (cascade SQL), ses fichiers R2, et anonymise le journal. */
export async function deleteAccount(db: Db, bucket: R2Bucket, userId: string): Promise<void> {
  const photos = await db.select({ key: visits.photoR2Key }).from(visits).where(and(eq(visits.userId, userId), isNotNull(visits.photoR2Key)));
  const docs = await db.select({ key: businessClaims.proofRef }).from(businessClaims)
    .where(and(eq(businessClaims.userId, userId), eq(businessClaims.proofType, 'document'), isNotNull(businessClaims.proofRef)));
  const keys = [...photos, ...docs].map((r) => r.key!).filter((k) => k.startsWith('visits/') || k.startsWith('claims/'));
  // Aussi tout ce qui traîne sous visits/{userId}/ (photo orpheline d'un upload interrompu).
  let cursor: string | undefined;
  do {
    const page = await bucket.list({ prefix: `visits/${userId}/`, cursor });
    keys.push(...page.objects.map((o) => o.key));
    cursor = page.truncated ? page.cursor : undefined;
  } while (cursor);
  if (keys.length) await bucket.delete([...new Set(keys)]);
  await forgetContributor(db, bucket, userId);
  // Sessions, comptes OAuth, favoris, visites, badges, revendications, journal de woffees, échanges, stickers achetés, avis (et leurs réponses), blocages (faits et reçus), amitiés et demandes d'amis (envoyées et reçues) : ON DELETE CASCADE.
  // Likes et signalements n'ont pas de clé étrangère vers le membre (`u:<id>`) : suppression explicite.
  await db.batch([
    db.delete(cafeLikes).where(eq(cafeLikes.voter, `u:${userId}`)),
    db.delete(reviewReports).where(eq(reviewReports.reporter, `u:${userId}`)),
    db.update(auditLog).set({ actorId: null }).where(eq(auditLog.actorId, userId)),
    db.delete(user).where(eq(user.id, userId)),
  ]);
}
