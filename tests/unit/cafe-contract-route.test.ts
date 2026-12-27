import { env } from 'cloudflare:workers';
import { applyD1Migrations } from 'cloudflare:test';
import type { APIContext } from 'astro';
import { beforeAll, describe, expect, it, vi } from 'vitest';
import { getDb } from '../../src/db/client';
import * as schema from '../../src/db/schema';
import { GET } from '../../src/pages/api/cafes/[city]/[cafe].json';

const now = new Date('2026-06-10T08:00:00Z');
const call = async (city: string | undefined, cafe: string | undefined) => {
  const res = await GET({ params: { city, cafe }, site: new URL('https://wheres.coffee'), url: new URL('http://localhost/api/cafes/x/y.json') } as unknown as APIContext);
  return { res, body: (await res.json()) as { v?: number; error?: string; cafe?: { slug: string; status: string; open: { state: string }; url: string } } };
};

beforeAll(async () => {
  await applyD1Migrations(env.DB, env.TEST_MIGRATIONS);
  const db = getDb(env);
  await db.insert(schema.countries).values({ id: 'be', slug: 'belgique', nameFr: 'Belgique', currency: 'EUR', status: 'published' });
  await db.insert(schema.cities).values([
    { id: 'lg', countryId: 'be', slug: 'liege', nameFr: 'Liège', lat: 50.63, lon: 5.57, status: 'published', updatedAt: now },
    { id: 'na', countryId: 'be', slug: 'namur', nameFr: 'Namur', lat: 50.46, lon: 4.86, status: 'draft', updatedAt: now },
  ]);
  const base = { lat: 50.64, lon: 5.57, createdAt: now, updatedAt: now, verifiedAt: now, address: 'Rue A 1', tags: [] };
  await db.insert(schema.cafes).values([
    { ...base, id: 'a', cityId: 'lg', slug: 'cafe-a', name: 'Café A', status: 'published' },
    { ...base, id: 'c', cityId: 'lg', slug: 'cafe-c', name: 'Brouillon', status: 'draft' },
    { ...base, id: 'f', cityId: 'lg', slug: 'cafe-f', name: 'Fermé F', status: 'closed' },
    { ...base, id: 'n', cityId: 'na', slug: 'cafe-n', name: 'Namur N', status: 'published' },
  ]);
});

describe('GET /api/cafes/{ville}/{cafe}.json', () => {
  it('café publié : 200, contrat v1, cache partagé de 5 minutes', async () => {
    const { res, body } = await call('liege', 'cafe-a');
    expect(res.status).toBe(200);
    expect(res.headers.get('cache-control')).toBe('public, s-maxage=300');
    expect(res.headers.get('content-type')).toContain('application/json');
    expect(body).toMatchObject({ v: 1, cafe: { slug: 'cafe-a', status: 'published', open: { state: 'unsure' }, url: 'https://wheres.coffee/fr/belgique/liege/cafe-a/' } });
  });
  it('nombre de requêtes en base', async () => {
    const spy = vi.spyOn(env.DB, 'prepare');
    await call('liege', 'cafe-a');
    const n = spy.mock.calls.length;
    spy.mockRestore();
    expect(n).toBe(16); // dont 7 pour les habitués, les avis et les alentours
  });
  it('café fermé pour de bon : la fiche répond encore, comme sur le web', async () => {
    expect((await call('liege', 'cafe-f')).body.cafe).toMatchObject({ status: 'closed', open: { state: 'closed_for_good' } });
  });
  it.each([
    ['café inconnu', 'liege', 'nulle-part'],
    ['statut non visible', 'liege', 'cafe-c'],
    ['ville non publiée', 'namur', 'cafe-n'],
    ['café d’une autre ville', 'namur', 'cafe-a'],
    ['majuscules', 'liege', 'Cafe-A'],
    ['chemin', 'liege', '../cafe-a'],
    ['espace et guillemet', 'liege', "cafe-a' OR 1=1"],
    ['trop long', 'liege', 'a'.repeat(81)],
    ['paramètre absent', 'liege', undefined],
    ['ville mal formée', 'liège', 'cafe-a'],
  ])('404 JSON : %s', async (_, city, cafe) => {
    const { res, body } = await call(city, cafe);
    expect(res.status).toBe(404);
    expect(body).toEqual({ error: 'not_found' });
  });
});
