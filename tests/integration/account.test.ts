import { env } from 'cloudflare:workers';
import { applyD1Migrations } from 'cloudflare:test';
import { beforeAll, describe, expect, it } from 'vitest';
import { eq } from 'drizzle-orm';
import { getDb } from '../../src/db/client';
import * as schema from '../../src/db/schema';
import { logAudit } from '../../src/domain/audit';
import { POST as deletePOST } from '../../src/pages/api/account/delete';
import { GET as exportGET } from '../../src/pages/api/account/export';

const db = getDb(env);
const now = new Date('2026-12-20T12:00:00Z');
// Astro.locals.user mocké : le middleware Better Auth (Task 6) le posera en vrai.
const HOUR = 3_600_000;
const ctx = (user: { id: string } | null, sessionAgeMs = HOUR) => ({ request: new Request('https://wheres.coffee/api/account/delete/', { method: 'POST' }), locals: { user, sessionStart: new Date(Date.now() - sessionAgeMs) }, redirect: (to: string, status: number) => new Response(null, { status, headers: { Location: to } }) }) as never;

beforeAll(async () => {
  await applyD1Migrations(env.DB, env.TEST_MIGRATIONS);
  await db.insert(schema.countries).values({ id: 'c1', slug: 'belgique', nameFr: 'Belgique', currency: 'EUR' });
  await db.insert(schema.cities).values({ id: 'ci1', countryId: 'c1', slug: 'liege', nameFr: 'Liège', lat: 50.63, lon: 5.57, updatedAt: now });
  await db.insert(schema.cafes).values({ id: 'k1', cityId: 'ci1', slug: 'k1', name: 'K1', address: 'x', lat: 50.6, lon: 5.5, createdAt: now, updatedAt: now });
  for (const id of ['u1', 'u2']) await db.insert(schema.user).values({ id, name: id, email: `${id}@example.com`, createdAt: now, updatedAt: now });
  await db.insert(schema.session).values([
    { id: 's1', userId: 'u1', token: 'jeton-de-session-u1', expiresAt: new Date('2027-01-01'), createdAt: now, updatedAt: now, ipAddress: '203.0.113.7', userAgent: 'Safari iPhone' },
    { id: 's2', userId: 'u2', token: 'jeton-de-session-u2', expiresAt: new Date('2027-01-01'), createdAt: now, updatedAt: now, ipAddress: '198.51.100.9' },
  ]);
  await db.insert(schema.account).values({ id: 'a1', userId: 'u1', accountId: 'google-sub-1', providerId: 'google', accessToken: 'jeton-acces', refreshToken: 'jeton-refresh', idToken: 'jeton-id', createdAt: now, updatedAt: now });
  await db.insert(schema.favorites).values({ userId: 'u1', cafeId: 'k1', createdAt: now });
  await db.insert(schema.visits).values([
    { id: 'v1', userId: 'u1', cafeId: 'k1', visitedOn: '2026-12-19', notePrivate: 'bon flat white', photoR2Key: 'visits/u1/a.webp', createdAt: now },
    { id: 'v2', userId: 'u2', cafeId: 'k1', visitedOn: '2026-12-19', photoR2Key: 'visits/u2/b.webp', createdAt: now },
  ]);
  await db.insert(schema.userBadges).values({ userId: 'u1', badgeId: 'first-sip', ruleVersion: 1, awardedAt: now });
  await env.MEDIA.put('visits/u1/a.webp', 'a');
  await env.MEDIA.put('visits/u1/orpheline.webp', 'o');
  await env.MEDIA.put('visits/u2/b.webp', 'b');
  await logAudit(db, 'u1', 'cafe.edit', 'cafe', 'k1', { field: 'phone' });
  await db.update(schema.user).set({ handle: 'marie', profilePublic: true }).where(eq(schema.user.id, 'u1'));
  await db.insert(schema.woffeeLedger).values([
    { id: 'w1', userId: 'u1', amount: 30, reason: 'visit', ref: 'v1', createdAt: now },
    { id: 'w2', userId: 'u2', amount: 5, reason: 'visit', ref: 'v2', createdAt: now },
  ]);
  await db.insert(schema.cafeLikes).values([
    { cafeId: 'k1', voter: 'u:u1', createdAt: now },
    { cafeId: 'k1', voter: 'u:u2', createdAt: now },
  ]);
  await db.insert(schema.offers).values({ id: 'o1', cafeId: 'k1', title: 'Cookie', cost: 10, stock: 3 });
  await db.insert(schema.redemptions).values({ id: 'r1', offerId: 'o1', userId: 'u1', code: 'ABCD-EFGH', createdAt: now });
});

describe('compte', () => {
  it('sans session : 401', async () => {
    expect((await exportGET(ctx(null))).status).toBe(401);
    expect((await deletePOST(ctx(null))).status).toBe(401);
  });

  it('l’export renvoie profil, favoris, visites et badges', async () => {
    const res = await exportGET(ctx({ id: 'u1' }));
    expect(res.headers.get('Cache-Control')).toBe('private, no-store');
    const data = await res.json() as Record<string, any>;
    expect(data.profile).toMatchObject({ id: 'u1', email: 'u1@example.com' });
    expect(data.favorites).toEqual([expect.objectContaining({ cafeId: 'k1' })]);
    expect(data.visits).toEqual([expect.objectContaining({ id: 'v1', notePrivate: 'bon flat white' })]);
    expect(data.badges).toEqual([expect.objectContaining({ badgeId: 'first-sip' })]);
    expect(data.profile).toMatchObject({ handle: 'marie', profilePublic: true });
    expect(data.woffees).toEqual([expect.objectContaining({ amount: 30, reason: 'visit', ref: 'v1' })]);
    expect(data.likes).toEqual([expect.objectContaining({ cafeId: 'k1' })]);
    expect(data.redemptions).toEqual([expect.objectContaining({ code: 'ABCD-EFGH', title: 'Cookie' })]);
  });

  it('l’export rend les sessions (IP, navigateur) et les comptes liés du membre, jamais un jeton ni la session d’un autre', async () => {
    const text = await (await exportGET(ctx({ id: 'u1' }))).text();
    const data = JSON.parse(text);
    expect(data.sessions).toEqual([{ createdAt: now.toISOString(), expiresAt: '2027-01-01T00:00:00.000Z', ipAddress: '203.0.113.7', userAgent: 'Safari iPhone' }]);
    expect(data.linkedAccounts).toEqual([{ providerId: 'google', createdAt: now.toISOString() }]);
    expect(text).not.toMatch(/jeton-|google-sub-1|198\.51\.100\.9/);
  });

  it('suppression avec une session de plus de 24 h : rien n’est effacé, « reconnecte-toi pour confirmer »', async () => {
    for (const age of [25 * HOUR, NaN]) { // NaN : date de connexion inconnue
      const res = await deletePOST(ctx({ id: 'u1' }, age));
      expect([res.status, res.headers.get('location')]).toEqual([303, '/fr/connexion/?next=%2Ffr%2Fprofil%2Fparametres%2F&erreur=confirmer']);
    }
    expect((await db.select().from(schema.user)).map((x) => x.id)).toEqual(['u1', 'u2']);
    expect(await env.MEDIA.get('visits/u1/a.webp')).not.toBeNull();
  });

  it('la suppression efface utilisateur, visites, photos R2, sessions et anonymise le journal', async () => {
    const res = await deletePOST(ctx({ id: 'u1' }, 23 * HOUR));
    expect([res.status, res.headers.get('location')]).toEqual([303, '/fr/?compte=supprime']);
    expect(await db.select().from(schema.user)).toEqual([expect.objectContaining({ id: 'u2' })]);
    expect((await db.select().from(schema.visits)).map((v) => v.id)).toEqual(['v2']);
    expect((await db.select().from(schema.session)).map((x) => x.id)).toEqual(['s2']); // les siennes seulement
    expect(await db.select().from(schema.account)).toHaveLength(0);
    expect(await db.select().from(schema.favorites)).toHaveLength(0);
    expect(await db.select().from(schema.userBadges)).toHaveLength(0);
    expect((await db.select().from(schema.woffeeLedger)).map((w) => w.userId)).toEqual(['u2']);
    expect((await db.select().from(schema.cafeLikes)).map((l) => l.voter)).toEqual(['u:u2']);
    expect(await db.select().from(schema.redemptions)).toHaveLength(0);
    expect(await env.MEDIA.get('visits/u1/a.webp')).toBeNull();
    expect(await env.MEDIA.get('visits/u1/orpheline.webp')).toBeNull();
    expect(await env.MEDIA.get('visits/u2/b.webp')).not.toBeNull();
    const [a] = await db.select().from(schema.auditLog);
    expect(a.actorId).toBeNull();
  });
});
