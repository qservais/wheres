import { eq } from 'drizzle-orm';
import { beforeEach, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { GET } from '../../src/pages/api/cities/[city].json';
import { callApp } from '../helpers/app';
import { seedWorld } from '../helpers/fixtures';

let db: Db;
beforeEach(async () => { db = await seedWorld(4); });
const get = (city: string) => callApp(GET, { params: { city } });

it('ville : textes, questions et tours, dans l’ordre de marche ; un café retiré n’y est plus', async () => {
  await db.update(s.cafes).set({ quartier: 'Outremeuse' });
  await db.update(s.cafes).set({ status: 'draft' }).where(eq(s.cafes.id, 'k4'));
  const { body, res } = await get('liege');
  expect(body).toMatchObject({ slug: 'liege', name: 'Liège', url: '/fr/belgique/liege/', cafeCount: 3, faq: expect.arrayContaining([expect.objectContaining({ q: expect.stringContaining('Liège') })]) });
  const tour = body.pages.find((p: any) => p.kind === 'quartier');
  expect(tour).toMatchObject({ slug: 'outremeuse', label: 'Outremeuse', url: '/fr/belgique/liege/quartier/outremeuse/', tourMeters: expect.any(Number) });
  expect(tour.cafes.map((c: any) => c.id).sort()).toEqual(['k1', 'k2', 'k3']);
  expect(res.headers.get('cache-control')).toBe('public, s-maxage=300');
});

it('ville inconnue, non publiée ou vide : 404', async () => {
  expect(await get('inconnue')).toMatchObject({ status: 404, body: { error: 'not_found' } });
  await db.update(s.cafes).set({ status: 'draft' });
  expect((await get('liege')).status).toBe(404);
  await db.update(s.cities).set({ status: 'draft' });
  expect((await get('liege')).status).toBe(404);
});
