import { env } from 'cloudflare:workers';
import { applyD1Migrations } from 'cloudflare:test';
import { beforeAll, describe, expect, it } from 'vitest';
import { eq } from 'drizzle-orm';
import { getDb } from '../../src/db/client';
import * as schema from '../../src/db/schema';
import { FakePlaceProvider } from '../../src/providers/place-provider';
import { confirmPlace, matchPlace, OpsError, publishCafe, removeMedia, setCafeStatus, setRole } from '../../scripts/ops/ops';

const db = getDb(env);
const now = new Date('2026-12-20T12:00:00Z');
const audits = async (action: string) => db.select().from(schema.auditLog).where(eq(schema.auditLog.action, action));

beforeAll(async () => {
  await applyD1Migrations(env.DB, env.TEST_MIGRATIONS);
  await db.insert(schema.countries).values({ id: 'c1', slug: 'belgique', nameFr: 'Belgique', currency: 'EUR', status: 'published' });
  await db.insert(schema.cities).values({ id: 'ci1', countryId: 'c1', slug: 'liege', nameFr: 'Liège', lat: 50.63, lon: 5.57, status: 'published', updatedAt: now });
  const cafe = (id: string, name: string, lat: number, lon: number) => ({ id, cityId: 'ci1', slug: id, name, address: 'Rue du Palais 2', lat, lon, status: 'draft' as const, createdAt: now, updatedAt: now });
  await db.insert(schema.cafes).values([
    cafe('utamu', "UTAMU Coffee'n Pastries", 50.6459, 5.5735),
    cafe('utamu-bis', "Utamu coffee’n pastries", 50.64593, 5.57352), // ~4 m, même nom normalisé
    cafe('autre', 'Autre Café', 50.62, 5.56),
  ]);
});

describe('scripts ops', () => {
  it('match-place affiche les candidats sans rien écrire', async () => {
    const fake = new FakePlaceProvider([{ placeId: 'ChIJ_candidate_1', displayName: 'UTAMU', formattedAddress: 'Rue du Palais 2' }]);
    const { candidates } = await matchPlace(db, fake, 'utamu');
    expect(candidates).toHaveLength(1);
    expect(fake.calls[0]).toEqual({ name: "UTAMU Coffee'n Pastries", address: 'Rue du Palais 2', city: 'Liège' });
    expect(await db.select().from(schema.placeLinks)).toHaveLength(0);
    expect(await db.select().from(schema.auditLog)).toHaveLength(0);
  });

  it('confirm-place écrit place_links (place_id seul) et journalise', async () => {
    await confirmPlace(db, 'utamu', 'ChIJ_candidate_1');
    const [link] = await db.select().from(schema.placeLinks);
    expect(link).toMatchObject({ cafeId: 'utamu', provider: 'google', placeId: 'ChIJ_candidate_1', matchStatus: 'confirmed' });
    const [a] = await audits('place.confirm');
    expect(a).toMatchObject({ actorId: 'claude-ops', entityId: 'utamu', payload: { placeId: 'ChIJ_candidate_1' } });
    await expect(confirmPlace(db, 'utamu', 'pas un id;')).rejects.toBeInstanceOf(OpsError);
  });

  it('publish-cafe signale un doublon (nom normalisé identique à < 50 m)', async () => {
    await expect(publishCafe(db, 'utamu-bis')).rejects.toThrow(/Doublon probable : utamu/);
    expect((await publishCafe(db, 'autre')).status).toBe('published');
    expect((await publishCafe(db, 'utamu-bis', { force: true })).status).toBe('published');
    expect(await audits('cafe.set_status')).toHaveLength(2);
  });

  it('set-status refuse un statut inconnu et journalise les changements', async () => {
    await expect(setCafeStatus(db, 'autre', 'open' as never)).rejects.toBeInstanceOf(OpsError);
    await setCafeStatus(db, 'autre', 'temp_closed');
    const last = (await audits('cafe.set_status')).at(-1)!;
    expect(last.payload).toEqual({ from: 'published', to: 'temp_closed' });
  });

  it('remove-media passe le média à removed et supprime l’objet R2', async () => {
    await env.MEDIA.put('cafes/utamu/1.webp', 'img');
    await db.insert(schema.cafeMedia).values({ id: 'm1', cafeId: 'utamu', r2Key: 'cafes/utamu/1.webp', sourceUrl: 'https://example.com/p', author: '@utamu', platform: 'instagram', retrievedAt: now });
    await removeMedia(db, env.MEDIA, 'm1');
    expect(await env.MEDIA.get('cafes/utamu/1.webp')).toBeNull();
    const [m] = await db.select().from(schema.cafeMedia);
    expect(m.status).toBe('removed');
    expect(await audits('media.remove')).toHaveLength(1);
  });

  it('set-role change le rôle et journalise', async () => {
    await db.insert(schema.user).values({ id: 'u1', name: 'Q', email: 'q@example.com', createdAt: now, updatedAt: now });
    await setRole(db, 'Q@example.com', 'editor');
    const [u] = await db.select().from(schema.user);
    expect(u.role).toBe('editor');
    expect((await audits('user.set_role'))[0].payload).toEqual({ from: 'user', to: 'editor' });
    await expect(setRole(db, 'inconnu@example.com', 'admin')).rejects.toBeInstanceOf(OpsError);
  });
});
