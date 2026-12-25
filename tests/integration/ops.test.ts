import { env } from 'cloudflare:workers';
import { applyD1Migrations } from 'cloudflare:test';
import { beforeAll, describe, expect, it } from 'vitest';
import { eq } from 'drizzle-orm';
import { getDb } from '../../src/db/client';
import * as schema from '../../src/db/schema';
import { FakePlaceProvider } from '../../src/providers/place-provider';
import { confirmPlace, excludeMember, matchPlace, OpsError, publishCafe, removeMedia, setCafeStatus, setQuartier, setRole } from '../../scripts/ops/ops';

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

  it('set-quartier : tout ou rien, rejouable, journalisé avec l’ancien nom ; un quartier inconnu demande --new', async () => {
    await expect(setQuartier(db, ['autre'], 'Le Caré')).rejects.toBeInstanceOf(OpsError);
    await expect(setQuartier(db, ['autre', 'absent'], 'Le Carré', { create: true })).rejects.toBeInstanceOf(OpsError);
    expect(await audits('cafe.set_quartier')).toHaveLength(0);
    expect(await setQuartier(db, ['autre'], 'Le Carré', { create: true })).toEqual([{ slug: 'autre', from: null, to: 'Le Carré' }]);
    expect(await setQuartier(db, ['autre'], 'Le Carré')).toEqual([]);
    const [a, ...more] = await audits('cafe.set_quartier');
    expect([a.entityId, a.payload, more.length]).toEqual(['autre', { from: null, to: 'Le Carré' }, 0]);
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
    expect(last).toMatchObject({ channel: 'mac', payload: { from: 'published', to: 'temp_closed', sensible: true } });
  });

  it('la sélection de référence de la ville suit le statut : listé dedans, fermé ou dépublié dehors', async () => {
    await db.insert(schema.collections).values({ id: 'ref', slug: 'liege-reference', kind: 'city_reference', cityId: 'ci1', titleFr: 'Liège' });
    const inRef = async () => (await db.select().from(schema.collectionItems).where(eq(schema.collectionItems.collectionId, 'ref'))).map((i) => i.cafeId).sort();
    await setCafeStatus(db, 'autre', 'published');
    await setCafeStatus(db, 'utamu', 'temp_closed');
    expect(await inRef()).toEqual(['autre', 'utamu']);
    await setCafeStatus(db, 'utamu', 'closed');
    await setCafeStatus(db, 'autre', 'published'); // rejouer ne duplique rien
    expect(await inRef()).toEqual(['autre']);
  });

  it('remove-media passe le média à removed et supprime l’objet R2', async () => {
    await env.MEDIA.put('cafes/utamu/1.webp', 'img');
    await env.MEDIA.put('cafes/utamu/1.w320.webp', 'img');
    await env.MEDIA.put('cafes/utamu/1.og.jpg', 'img');
    await db.insert(schema.cafeMedia).values({ id: 'm1', cafeId: 'utamu', r2Key: 'cafes/utamu/1.webp', sourceUrl: 'https://example.com/p', author: '@utamu', platform: 'instagram', retrievedAt: now });
    await removeMedia(db, env.MEDIA, 'm1');
    expect(await env.MEDIA.get('cafes/utamu/1.webp')).toBeNull();
    expect(await env.MEDIA.get('cafes/utamu/1.w320.webp')).toBeNull();
    expect(await env.MEDIA.get('cafes/utamu/1.og.jpg')).toBeNull();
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

  it('exclude-member retire les avis et le compte, journalise la raison sans l’e-mail ; refuse un rôle, un inconnu, une raison vide', async () => {
    await db.insert(schema.user).values([
      { id: 'abus', name: 'A', email: 'abus@example.com', createdAt: now, updatedAt: now },
      { id: 'sage', name: 'S', email: 'sage@example.com', createdAt: now, updatedAt: now },
    ]);
    const review = (id: string, userId: string, cafeId: string) => ({ id, userId, cafeId, body: 'x', createdAt: now, updatedAt: now });
    await db.insert(schema.reviews).values([review('r1', 'abus', 'utamu'), review('r2', 'abus', 'autre'), review('r3', 'sage', 'utamu')]);
    await db.insert(schema.reviewReports).values({ reviewId: 'r1', reporter: 'u:sage', createdAt: now });
    await db.insert(schema.userBlocks).values({ blockerId: 'sage', blockedId: 'abus', createdAt: now });

    await expect(excludeMember(db, env.MEDIA, 'q@example.com', 'test')).rejects.toThrow(/editor/); // rôle posé par le test précédent
    await expect(excludeMember(db, env.MEDIA, 'inconnu@example.com', 'test')).rejects.toBeInstanceOf(OpsError);
    await expect(excludeMember(db, env.MEDIA, 'abus@example.com', ' ')).rejects.toBeInstanceOf(OpsError);
    expect(await excludeMember(db, env.MEDIA, 'Abus@example.com', 'injures répétées')).toEqual({ id: 'abus', reviews: 2 });

    expect((await db.select().from(schema.user)).map((u) => u.id).sort()).toEqual(['sage', 'u1']);
    expect((await db.select().from(schema.reviews)).map((r) => r.id)).toEqual(['r3']);
    expect(await db.select().from(schema.reviewReports)).toEqual([]);
    expect(await db.select().from(schema.userBlocks)).toEqual([]);
    const [a] = await audits('user.exclude');
    expect(a).toMatchObject({ actorId: 'claude-ops', entityId: 'abus', payload: { reason: 'injures répétées', reviews: 2 } });
    expect(JSON.stringify(a)).not.toContain('example.com');
  });
});
