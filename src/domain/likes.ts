// Likes sans compte. voter = `u:<userId>` pour un membre, sinon `a:` + SHA-256(sel + identifiant du cookie).
// Un like ne rapporte aucun woffee (anti-triche).
import { and, count, countDistinct, eq, inArray, like } from 'drizzle-orm';
import type { Db } from '../db/client';
import { cafeLikes, visits } from '../db/schema';
import { visibleCafe } from './collection';

export const LIKE_COOKIE = 'wc_like';

export async function anonVoter(anonId: string, salt: string): Promise<string> {
  const h = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(`${salt}:${anonId}`));
  return 'a:' + [...new Uint8Array(h)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

async function likeCount(db: Db, cafeId: string): Promise<number> {
  return (await db.select({ n: count() }).from(cafeLikes).where(eq(cafeLikes.cafeId, cafeId)).get())?.n ?? 0;
}

/** Aimer / ne plus aimer. NotFoundError si le café n'est pas visible. */
export async function toggleLike(db: Db, cafeId: string, voter: string): Promise<{ liked: boolean; count: number }> {
  await visibleCafe(db, cafeId);
  const del = await db.delete(cafeLikes).where(and(eq(cafeLikes.cafeId, cafeId), eq(cafeLikes.voter, voter))).returning();
  if (!del.length) await db.insert(cafeLikes).values({ cafeId, voter, createdAt: new Date() }).onConflictDoNothing();
  return { liked: !del.length, count: await likeCount(db, cafeId) };
}

/** Compteurs d'une liste de cafés (0 inclus) et ceux que `voter` aime. */
export async function likeCounts(db: Db, cafeIds: string[], voter: string | null) {
  const counts: Record<string, number> = Object.fromEntries(cafeIds.map((id) => [id, 0]));
  if (!cafeIds.length) return { counts, liked: [] as string[] };
  const rows = await db.select({ cafeId: cafeLikes.cafeId, n: count() }).from(cafeLikes)
    .where(inArray(cafeLikes.cafeId, cafeIds)).groupBy(cafeLikes.cafeId);
  for (const r of rows) counts[r.cafeId] = r.n;
  const liked = voter
    ? (await db.select({ cafeId: cafeLikes.cafeId }).from(cafeLikes).where(and(eq(cafeLikes.voter, voter), inArray(cafeLikes.cafeId, cafeIds)))).map((r) => r.cafeId)
    : [];
  return { counts, liked };
}

/**
 * Tri d'Explorer : « j'aime » des membres et membres passés, par café. Chaque membre compte une fois, passage confirmé ou noté.
 * Les « j'aime » sans compte s'affichent mais ne classent pas : sans cookie, chaque requête est un nouveau votant.
 */
export async function cafeTallies(db: Db) {
  const [likes, visited] = await Promise.all([
    db.select({ id: cafeLikes.cafeId, n: count() }).from(cafeLikes).where(like(cafeLikes.voter, 'u:%')).groupBy(cafeLikes.cafeId),
    db.select({ id: visits.cafeId, n: countDistinct(visits.userId) }).from(visits).groupBy(visits.cafeId),
  ]);
  const map = (rows: { id: string; n: number }[]) => new Map(rows.map((r) => [r.id, r.n]));
  return { likes: map(likes), visites: map(visited) };
}
