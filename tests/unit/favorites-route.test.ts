import { env } from 'cloudflare:workers';
import { applyD1Migrations } from 'cloudflare:test';
import type { APIContext } from 'astro';
import { beforeAll, expect, it } from 'vitest';
import { getDb } from '../../src/db/client';
import * as schema from '../../src/db/schema';
import { GET } from '../../src/pages/api/favorites';

const now = new Date('2026-06-10T08:00:00Z');
const call = async (ids: string, user?: { id: string }) => {
  const res = await GET({ locals: { user }, url: new URL(`http://localhost/api/favorites/?ids=${ids}`) } as unknown as APIContext);
  return { res, body: (await res.json()) as { signedIn: boolean; favorites: string[] } };
};

beforeAll(async () => {
  await applyD1Migrations(env.DB, env.TEST_MIGRATIONS);
  const db = getDb(env);
  await db.insert(schema.countries).values({ id: 'be', slug: 'belgique', nameFr: 'Belgique', currency: 'EUR', status: 'published' });
  await db.insert(schema.cities).values({ id: 'lg', countryId: 'be', slug: 'liege', nameFr: 'Liège', lat: 50.63, lon: 5.57, status: 'published', updatedAt: now });
  const base = { lat: 50.64, lon: 5.57, createdAt: now, updatedAt: now, verifiedAt: now, address: 'Rue A 1', tags: [], cityId: 'lg', status: 'published' as const };
  await db.insert(schema.cafes).values([{ ...base, id: 'a', slug: 'cafe-a', name: 'A' }, { ...base, id: 'b', slug: 'cafe-b', name: 'B' }]);
  const u = { name: 'x', emailVerified: true, createdAt: now, updatedAt: now };
  await db.insert(schema.user).values([{ ...u, id: 'u1', email: 'u1@example.test' }, { ...u, id: 'u2', email: 'u2@example.test' }]);
  await db.insert(schema.favorites).values([{ userId: 'u1', cafeId: 'a', createdAt: now }, { userId: 'u2', cafeId: 'b', createdAt: now }]);
});

it('membre : seulement ses propres favoris parmi les cafés demandés, jamais en cache partagé', async () => {
  const { res, body } = await call('a,b,inconnu', { id: 'u1' });
  expect(body).toEqual({ signedIn: true, favorites: ['a'] });
  expect(res.headers.get('cache-control')).toBe('private, no-store');
  expect((await call('b', { id: 'u1' })).body.favorites).toEqual([]);
});

it('invité : rien, sans redirection ; aucun identifiant : rien', async () => {
  const guest = await call('a,b');
  expect(guest.res.status).toBe(200);
  expect(guest.body).toEqual({ signedIn: false, favorites: [] });
  expect((await call('', { id: 'u1' })).body).toEqual({ signedIn: true, favorites: [] });
});
