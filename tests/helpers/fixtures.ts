import { env } from 'cloudflare:workers';
import { applyD1Migrations } from 'cloudflare:test';
import { getDb, type Db } from '../../src/db/client';
import * as s from '../../src/db/schema';

export const NOW = new Date('2026-12-20T12:00:00Z');
export const LIEGE = { lat: 50.6326, lon: 5.5797 };

/** Pays, ville(s) et `n` cafés publiés à Liège (k1…kn), plus une liste de référence v1 avec ces cafés. */
export async function seedWorld(n = 12): Promise<Db> {
  await applyD1Migrations(env.DB, env.TEST_MIGRATIONS);
  const db = getDb(env);
  await db.insert(s.countries).values({ id: 'be', slug: 'belgique', nameFr: 'Belgique', currency: 'EUR', status: 'published' }).onConflictDoNothing();
  await db.insert(s.cities).values({ id: 'lg', countryId: 'be', slug: 'liege', nameFr: 'Liège', ...LIEGE, status: 'published', updatedAt: NOW }).onConflictDoNothing();
  for (let i = 1; i <= n; i++) {
    await db.insert(s.cafes).values({
      id: `k${i}`, cityId: 'lg', slug: `cafe-${i}`, name: `Café ${i}`, address: `Rue ${i}`,
      lat: LIEGE.lat + i * 0.001, lon: LIEGE.lon, status: 'published', createdAt: NOW, updatedAt: NOW,
    }).onConflictDoNothing();
  }
  await db.insert(s.collections).values({ id: 'ref-lg', slug: 'liege-reference', kind: 'city_reference', cityId: 'lg', version: 1, titleFr: 'Liège' }).onConflictDoNothing();
  for (let i = 1; i <= n; i++) await db.insert(s.collectionItems).values({ collectionId: 'ref-lg', version: 1, cafeId: `k${i}` }).onConflictDoNothing();
  return db;
}

export async function seedUser(db: Db, id: string, role: 'user' | 'editor' | 'admin' = 'user') {
  await db.insert(s.user).values({ id, name: id, email: `${id}@example.com`, emailVerified: true, role, createdAt: NOW, updatedAt: NOW }).onConflictDoNothing();
  return { id, name: id, email: `${id}@example.com`, emailVerified: true, role, publicName: null, lang: 'fr', image: null, createdAt: NOW, updatedAt: NOW };
}

/** Contexte Astro minimal pour appeler un endpoint directement. */
export function apiCtx(request: Request, user: unknown, params: Record<string, string> = {}) {
  return {
    request, url: new URL(request.url), params, locals: { user },
    redirect: (path: string, status = 302) => new Response(null, { status, headers: { location: path } }),
  } as any;
}
