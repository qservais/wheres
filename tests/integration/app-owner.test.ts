import { env } from 'cloudflare:workers';
import { reset } from 'cloudflare:test';
import { eq } from 'drizzle-orm';
import { beforeEach, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { OPS_ACTOR } from '../../src/domain/audit';
import { createClaim, decideClaim } from '../../src/domain/claims';
import { GET as claimOf, POST as claim } from '../../src/pages/api/claims';
import { GET as home } from '../../src/pages/api/owner';
import { GET as cafe, POST as edit } from '../../src/pages/api/owner/[cafe]';
import { callApp } from '../helpers/app';
import { seedUser, seedWorld } from '../helpers/fixtures';

let db: Db, own: Awaited<ReturnType<typeof seedUser>>, zoe: typeof own, claimId: string;
beforeEach(async () => {
  await reset(); db = await seedWorld(2);
  [own, zoe] = [await seedUser(db, 'own'), await seedUser(db, 'zoe')];
  const c = await createClaim(db, 'own', 'k1', { role: 'Gérant·e', proEmail: 'own@cafe.be', proofType: 'phone_callback', proofRef: '+3241234567' });
  await decideClaim(db, OPS_ACTOR, claimId = c.id, 'verified');
});
const at = (user: unknown, id = 'k1') => callApp(cafe, { user, params: { cafe: id } });
const put = (user: unknown, form: Record<string, string>, more = {}) => callApp(edit, { user, params: { cafe: 'k1' }, form, ...more });

it('la fiche à gérer : son gérant seulement ; un droit retiré ferme la porte', async () => {
  expect((await at(null)).body).toEqual({ signedIn: false });
  expect((await at(zoe)).status).toBe(403);
  expect((await at(own, 'k2')).status).toBe(403);
  expect((await at(own)).body).toMatchObject({ signedIn: true, cafe: { id: 'k1', name: 'Café 1' }, pending: { name: null, photos: 0 }, hours: [], exceptions: [], reviews: [] });
  expect((await callApp(home, { user: own })).body).toMatchObject({ cafes: [{ id: 'k1', name: 'Café 1' }], claims: [] });
  expect((await callApp(home, { user: zoe })).body).toEqual({ signedIn: true, cafes: [], claims: [] });
  expect((await callApp(home)).body).toEqual({ signedIn: false });
  await decideClaim(db, OPS_ACTOR, claimId, 'revoked', 'test');
  expect((await at(own)).status).toBe(403);
  expect((await put(own, { section: 'infos', phone: '+32 4 222 33 44' })).status).toBe(403);
});

it('modifier : { pending } en JSON, refus écrit, 401, 403 et 503 sans écriture', async () => {
  const phone = { section: 'infos', phone: '+32 4 222 33 44' };
  expect((await put(null, phone)).status).toBe(401);
  expect((await put(null, phone, { down: true })).status).toBe(503);
  expect((await put(zoe, phone)).status).toBe(403);
  expect(await db.select().from(s.editRequests)).toEqual([]);
  expect((await put(own, phone)).body).toEqual({ pending: false });
  expect((await put(own, { section: 'infos', name: 'Nouveau nom' })).body).toEqual({ pending: true });
  expect((await put(own, { section: 'hours', 'opens-0': '08:00', 'closes-0': '17:00' })).body).toEqual({ pending: false });
  expect(await put(own, { section: 'infos', website: 'http://x' })).toMatchObject({ status: 422, body: { error: 'Les liens doivent commencer par https://' } });
  expect((await put(own, phone, { html: true })).location).toContain('ok=1');
  expect((await at(own)).body).toMatchObject({ cafe: { name: 'Café 1', phone: '+32 4 222 33 44' }, pending: { name: 'Nouveau nom' }, hours: [{ weekday: 0, opens: '08:00', closes: '17:00' }] });
});

it('revendiquer : l’état de ma demande, jamais celle d’un autre', async () => {
  const state = (user: unknown, id = 'k2') => callApp(claimOf, { user, query: `?cafeId=${id}` });
  const send = (user: unknown, more = {}) => callApp(claim, { user, form: { cafeId: 'k2', role: 'Gérant·e', proEmail: 'zoe@cafe.be', proofType: 'domain_challenge' }, ...more });
  expect((await state(null)).body).toEqual({ signedIn: false });
  expect((await state(zoe)).body).toMatchObject({ state: 'none', claim: null });
  expect((await send(null)).status).toBe(401);
  expect((await send(null, { down: true })).status).toBe(503);
  const sent = await send(zoe);
  expect(sent).toMatchObject({ status: 201, body: { claim: { status: 'pending', challengeToken: expect.stringMatching(/^wc-/) } } });
  expect((await state(zoe)).body).toMatchObject({ state: 'pending', claim: { challengeToken: sent.body.claim.challengeToken, proEmail: 'zoe@cafe.be' } });
  expect((await callApp(home, { user: zoe })).body.claims).toMatchObject([{ cafeId: 'k2', statusLabel: 'En cours de vérification' }]);
  expect((await at(zoe, 'k2')).status).toBe(403); // demander ne donne aucun droit
  const other = await state(own);
  expect(other.body).toMatchObject({ state: 'none', claim: null });
  expect(other.text).not.toMatch(/wc-|zoe/);
  expect(await send(zoe)).toMatchObject({ status: 409, body: { error: expect.any(String) } });
  expect((await state(own, 'k1')).body).toMatchObject({ state: 'manager', claim: null });
  await db.update(s.cafes).set({ status: 'draft' }).where(eq(s.cafes.id, 'k2'));
  expect((await state(zoe)).status).toBe(404);
  expect((await callApp(claimOf, { user: zoe })).status).toBe(400);
  expect((await env.MEDIA.list({ prefix: 'claims/' })).objects).toEqual([]);
});
