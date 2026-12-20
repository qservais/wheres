import { env } from 'cloudflare:workers';
import { applyD1Migrations } from 'cloudflare:test';
import { beforeAll, describe, expect, it } from 'vitest';
import { getDb } from '../../src/db/client';
import * as schema from '../../src/db/schema';

beforeAll(async () => {
  await applyD1Migrations(env.DB, env.TEST_MIGRATIONS);
});

const now = new Date('2026-12-20T12:00:00Z');

async function seedCafe(db: ReturnType<typeof getDb>) {
  await db.insert(schema.countries).values({ id: 'c1', slug: 'belgique', nameFr: 'Belgique', currency: 'EUR', status: 'published' });
  await db.insert(schema.cities).values({ id: 'ci1', countryId: 'c1', slug: 'liege', nameFr: 'Liège', lat: 50.6326, lon: 5.5797, status: 'published', updatedAt: now });
  await db.insert(schema.cafes).values({
    id: 'k1', cityId: 'ci1', slug: 'cafe-test', name: 'Café Test', address: 'Rue X 1', lat: 50.64, lon: 5.57,
    status: 'published', createdAt: now, updatedAt: now,
  });
  await db.insert(schema.user).values({ id: 'u1', name: 'Test', email: 't@example.com', emailVerified: false, createdAt: now, updatedAt: now });
}

describe('schéma D1', () => {
  it('les migrations créent toutes les tables', async () => {
    const { results } = await env.DB.prepare("SELECT name FROM sqlite_master WHERE type='table'").all<{ name: string }>();
    const names = results.map((r) => r.name);
    for (const t of [
      'countries', 'cities', 'cafes', 'field_sources', 'cafe_media', 'place_links', 'opening_hours', 'opening_exceptions',
      'user', 'session', 'account', 'verification', 'favorites', 'visits', 'collections', 'collection_items', 'user_badges',
      'business_claims', 'business_managers', 'edit_requests', 'audit_log', 'api_usage',
    ]) expect(names).toContain(t);
  });

  it('refuse deux favoris identiques', async () => {
    const db = getDb(env);
    await seedCafe(db);
    await db.insert(schema.favorites).values({ userId: 'u1', cafeId: 'k1', createdAt: now });
    await expect(db.insert(schema.favorites).values({ userId: 'u1', cafeId: 'k1', createdAt: now })).rejects.toThrow();
  });

  it("refuse cafes.status = 'open'", async () => {
    await expect(
      env.DB.prepare(
        "INSERT INTO cafes (id, city_id, slug, name, address, lat, lon, status, created_at, updated_at) VALUES ('k2','ci1','x','X','A',0,0,'open',0,0)",
      ).run(),
    ).rejects.toThrow(/CHECK/);
  });

  it('nouveau user : rôle user par défaut', async () => {
    const db = getDb(env);
    const [u] = await db.insert(schema.user).values({ id: 'u2', name: 'B', email: 'b@example.com', emailVerified: true, createdAt: now, updatedAt: now }).returning();
    expect(u.role).toBe('user');
  });
});
