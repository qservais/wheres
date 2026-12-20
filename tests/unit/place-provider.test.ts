import { env } from 'cloudflare:workers';
import { applyD1Migrations } from 'cloudflare:test';
import { beforeAll, beforeEach, describe, expect, it, vi } from 'vitest';
import { getDb } from '../../src/db/client';
import * as schema from '../../src/db/schema';
import { DAILY_TEXT_SEARCH_CAP, GooglePlaceProvider, markStalePlaceLinks, PlaceProviderError, QuotaExceeded } from '../../src/providers/place-provider';

const db = getDb(env);
const now = new Date('2026-12-20T12:00:00Z');
const q = { name: "UTAMU Coffee'n Pastries", address: 'Rue du Palais 2', city: 'Liège' };
const okBody = { places: [{ id: 'ChIJ_test_place_id', displayName: { text: 'UTAMU', languageCode: 'fr' }, formattedAddress: 'Rue du Palais 2, 4000 Liège' }] };

beforeAll(() => applyD1Migrations(env.DB, env.TEST_MIGRATIONS));
beforeEach(async () => { await db.delete(schema.apiUsage); });

const provider = (fetchFn: typeof fetch) => new GooglePlaceProvider({ GOOGLE_PLACES_SERVER_KEY: 'k' }, db, fetchFn, () => now);

describe('GooglePlaceProvider', () => {
  it('envoie le masque de champs minimal et compte l’appel', async () => {
    const fetchFn = vi.fn(async () => Response.json(okBody));
    const res = await provider(fetchFn as unknown as typeof fetch).searchCandidates(q);
    expect(res).toEqual([{ placeId: 'ChIJ_test_place_id', displayName: 'UTAMU', formattedAddress: 'Rue du Palais 2, 4000 Liège' }]);
    const init = (fetchFn.mock.calls[0] as unknown as [string, RequestInit])[1];
    expect((init.headers as Record<string, string>)['X-Goog-FieldMask']).toBe('places.id,places.displayName,places.formattedAddress');
    const [usage] = await db.select().from(schema.apiUsage);
    expect(usage).toMatchObject({ day: '2026-12-20', api: 'places.searchText', count: 1 });
  });

  it('la 201e requête du jour lève QuotaExceeded sans appel réseau', async () => {
    await db.insert(schema.apiUsage).values({ day: '2026-12-20', api: 'places.searchText', count: DAILY_TEXT_SEARCH_CAP - 1 });
    const fetchFn = vi.fn(async () => Response.json(okBody));
    const p = provider(fetchFn as unknown as typeof fetch);
    await p.searchCandidates(q); // 200e : passe
    await expect(p.searchCandidates(q)).rejects.toBeInstanceOf(QuotaExceeded);
    expect(fetchFn).toHaveBeenCalledTimes(1);
    const [usage] = await db.select().from(schema.apiUsage);
    expect(usage.count).toBe(DAILY_TEXT_SEARCH_CAP);
  });

  it.each([403, 429])('HTTP %i → erreur typée, corps jamais loggé ni exposé', async (status) => {
    const secret = 'CORPS-GOOGLE-SECRET';
    const log = vi.spyOn(console, 'log'); const err = vi.spyOn(console, 'error'); const warn = vi.spyOn(console, 'warn');
    const fetchFn = vi.fn(async () => new Response(JSON.stringify({ error: { message: secret } }), { status }));
    const e = await provider(fetchFn as unknown as typeof fetch).searchCandidates(q).catch((x) => x);
    expect(e).toBeInstanceOf(PlaceProviderError);
    expect(e.status).toBe(status);
    expect(JSON.stringify({ m: e.message, s: e.stack })).not.toContain(secret);
    for (const spy of [log, err, warn]) expect(JSON.stringify(spy.mock.calls)).not.toContain(secret);
  });
});

describe('cron stale', () => {
  it('marque stale les place_links vérifiés il y a plus de 12 mois, pas les autres', async () => {
    await db.insert(schema.countries).values({ id: 'c1', slug: 'belgique', nameFr: 'Belgique', currency: 'EUR' });
    await db.insert(schema.cities).values({ id: 'ci1', countryId: 'c1', slug: 'liege', nameFr: 'Liège', lat: 50.63, lon: 5.57, updatedAt: now });
    for (const id of ['old', 'fresh', 'never']) {
      await db.insert(schema.cafes).values({ id, cityId: 'ci1', slug: id, name: id, address: 'x', lat: 50.6, lon: 5.5, createdAt: now, updatedAt: now });
    }
    const old = new Date('2025-11-01T00:00:00Z');
    await db.insert(schema.placeLinks).values([
      { cafeId: 'old', placeId: 'ChIJold000000', matchStatus: 'confirmed', matchedAt: old, checkedAt: old },
      { cafeId: 'fresh', placeId: 'ChIJfresh0000', matchStatus: 'confirmed', matchedAt: old, checkedAt: new Date('2026-06-01T00:00:00Z') },
      { cafeId: 'never', placeId: 'ChIJnever0000', matchStatus: 'proposed', matchedAt: old },
    ]);
    expect(await markStalePlaceLinks(db, now)).toBe(2);
    const rows = Object.fromEntries((await db.select().from(schema.placeLinks)).map((r) => [r.cafeId, r.matchStatus]));
    expect(rows).toEqual({ old: 'stale', fresh: 'confirmed', never: 'stale' });
  });
});
