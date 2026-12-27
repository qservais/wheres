import { env } from 'cloudflare:workers';
import { applyD1Migrations } from 'cloudflare:test';
import type { APIContext } from 'astro';
import { beforeAll, expect, it } from 'vitest';
import { getDb } from '../../src/db/client';
import * as schema from '../../src/db/schema';
import { todayInBrussels } from '../../src/domain/secret-stickers';
import { GET } from '../../src/pages/api/visits';

const now = new Date(), today = todayInBrussels();
const call = async (cafeId: string, user?: { id: string }) => {
  const res = await GET({ locals: { user }, url: new URL(`http://localhost/api/visits/?cafeId=${cafeId}`) } as unknown as APIContext);
  return { res, body: await res.json() };
};

beforeAll(async () => {
  await applyD1Migrations(env.DB, env.TEST_MIGRATIONS);
  const db = getDb(env);
  await db.insert(schema.countries).values({ id: 'be', slug: 'belgique', nameFr: 'Belgique', currency: 'EUR', status: 'published' });
  await db.insert(schema.cities).values({ id: 'lg', countryId: 'be', slug: 'liege', nameFr: 'Liège', lat: 50.63, lon: 5.57, status: 'published', updatedAt: now });
  const base = { lat: 50.64, lon: 5.57, createdAt: now, updatedAt: now, verifiedAt: now, address: 'Rue A 1', tags: [], cityId: 'lg', status: 'published' as const };
  await db.insert(schema.cafes).values(['a', 'b', 'c'].map((id) => ({ ...base, id, slug: `cafe-${id}`, name: id })));
  const u = { name: 'x', emailVerified: true, createdAt: now, updatedAt: now };
  await db.insert(schema.user).values([{ ...u, id: 'u1', email: 'u1@example.test' }, { ...u, id: 'u2', email: 'u2@example.test' }]);
  await db.insert(schema.visits).values([
    { id: 'v1', userId: 'u1', cafeId: 'a', visitedOn: today, confirmation: 'confirmed', confirmedAt: now, notePrivate: 'secret', createdAt: now },
    { id: 'v2', userId: 'u1', cafeId: 'a', visitedOn: '2026-01-02', confirmation: 'declared', createdAt: now },
    { id: 'v3', userId: 'u1', cafeId: 'b', visitedOn: today, retro: 'unknown', createdAt: now }, // souvenir sans date : porte le jour de saisie
    { id: 'v4', userId: 'u2', cafeId: 'c', visitedOn: today, createdAt: now },
  ]);
});

it('membre : son passage du jour et son nombre de passages, sans note, jamais en cache partagé', async () => {
  const { res, body } = await call('a', { id: 'u1' });
  expect(body).toEqual({ signedIn: true, today: { id: 'v1', confirmation: 'confirmed', confirmedAt: +now }, visits: 2 });
  expect(res.headers.get('cache-control')).toBe('private, no-store');
});

it('un souvenir sans date n’est pas un passage du jour ; le passage d’un autre membre ne se voit pas', async () => {
  expect((await call('b', { id: 'u1' })).body).toEqual({ signedIn: true, today: null, visits: 1 });
  expect((await call('c', { id: 'u1' })).body).toEqual({ signedIn: true, today: null, visits: 0 });
});

it('invité : rien, sans redirection', async () => {
  const { res, body } = await call('a');
  expect(res.status).toBe(200);
  expect(body).toEqual({ signedIn: false, today: null, visits: 0 });
});
