// Droits RGPD : export (accès/portabilité) et suppression du compte.
import { and, eq, isNotNull } from 'drizzle-orm';
import type { Db } from '../db/client';
import { auditLog, businessClaims, favorites, user, userBadges, visits } from '../db/schema';

export async function exportAccount(db: Db, userId: string) {
  const [profile] = await db.select({
    id: user.id, name: user.name, email: user.email, publicName: user.publicName, lang: user.lang, role: user.role, createdAt: user.createdAt,
  }).from(user).where(eq(user.id, userId));
  if (!profile) return null;
  const [favs, vis, badges, claims] = await Promise.all([
    db.select({ cafeId: favorites.cafeId, createdAt: favorites.createdAt }).from(favorites).where(eq(favorites.userId, userId)),
    db.select({ id: visits.id, cafeId: visits.cafeId, visitedOn: visits.visitedOn, confirmation: visits.confirmation, notePrivate: visits.notePrivate, hasPhoto: isNotNull(visits.photoR2Key), createdAt: visits.createdAt }).from(visits).where(eq(visits.userId, userId)),
    db.select({ badgeId: userBadges.badgeId, ruleVersion: userBadges.ruleVersion, awardedAt: userBadges.awardedAt }).from(userBadges).where(eq(userBadges.userId, userId)),
    db.select({ id: businessClaims.id, cafeId: businessClaims.cafeId, role: businessClaims.role, proEmail: businessClaims.proEmail, status: businessClaims.status, createdAt: businessClaims.createdAt }).from(businessClaims).where(eq(businessClaims.userId, userId)),
  ]);
  return { exportedAt: new Date().toISOString(), profile, favorites: favs, visits: vis, badges, claims };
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
  // Sessions, comptes OAuth, favoris, visites, badges, revendications : ON DELETE CASCADE.
  await db.batch([
    db.update(auditLog).set({ actorId: null }).where(eq(auditLog.actorId, userId)),
    db.delete(user).where(eq(user.id, userId)),
  ]);
}
