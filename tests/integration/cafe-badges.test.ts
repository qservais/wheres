import { eq } from 'drizzle-orm';
import { beforeEach, describe, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { popularCafeIds } from '../../src/domain/cafe-badges';
import { getCafe, listPublishedCafes } from '../../src/domain/cafes';
import { appliquer, OpsError, publishCafe, setCafeStatus } from '../../scripts/ops/ops';
import { seedUser, seedWorld } from '../helpers/fixtures';

const now = new Date('2026-12-21T12:00:00Z');
const daysAgo = (d: number) => new Date(now.getTime() - d * 86_400_000);
const members = ['m1', 'm2', 'm3', 'm4', 'm5'];
const visit = (userId: string, cafeId: string, confirmation: 'declared' | 'confirmed', at: Date) => db.insert(s.visits).values({
  id: `${userId}-${cafeId}-${at.getTime()}`, userId, cafeId, visitedOn: at.toISOString().slice(0, 10), confirmation,
  createdAt: at, confirmedAt: confirmation === 'confirmed' ? at : null,
});
const audits = (action: string) => db.select().from(s.auditLog).where(eq(s.auditLog.action, action));

let db: Db;
beforeEach(async () => {
  db = await seedWorld(20);
  await db.batch([db.delete(s.visits), db.delete(s.cafeLikes), db.delete(s.auditLog), db.delete(s.user)]);
  await db.update(s.cafes).set({ guidePublishedAt: null, institutionAt: null, institutionReason: null, popularSuppressedAt: null, status: 'published' });
  for (const m of members) await seedUser(db, m);
});

describe('« Nouveau ! » : date de première publication', () => {
  it('posée à la première publication, jamais réécrite ensuite', async () => {
    await setCafeStatus(db, 'k1', 'draft');
    const first = await publishCafe(db, 'k1');
    expect(first.guidePublishedAt).toBeInstanceOf(Date);
    await setCafeStatus(db, 'k1', 'temp_closed');
    await publishCafe(db, 'k1');
    const [row] = await db.select().from(s.cafes).where(eq(s.cafes.id, 'k1'));
    expect(row.guidePublishedAt!.getTime()).toBe(first.guidePublishedAt!.getTime());
    expect((await getCafe(db, 'liege', 'cafe-1'))!.badges).toEqual(['new']);
  });

  it('café importé (date inconnue) : aucun badge, et un passage hors publication ne pose rien', async () => {
    await setCafeStatus(db, 'k2', 'temp_closed');
    const [row] = await db.select().from(s.cafes).where(eq(s.cafes.id, 'k2'));
    expect(row.guidePublishedAt).toBeNull();
    expect((await getCafe(db, 'liege', 'cafe-2'))!.badges).toEqual([]);
  });
});

describe('« Institution »', () => {
  it('décision manuelle avec raison, journalisée ; raison jamais exposée', async () => {
    await expect((async () => appliquer(db, 'cafe institution', { cafe: 'k3', valeur: 'oui', raison: '  ' }))()).rejects.toBeInstanceOf(OpsError);
    await appliquer(db, 'cafe institution', { cafe: 'k3', valeur: 'oui', raison: 'Torréfacteur liégeois depuis 1950' });
    const card = (await listPublishedCafes(db)).find((c) => c.id === 'k3')!;
    expect(card.badges).toEqual(['institution']);
    expect(JSON.stringify(card)).not.toContain('1950');
    expect(await audits('cafe.institution_set')).toHaveLength(1);
    await appliquer(db, 'cafe institution', { cafe: 'k3', valeur: 'non', raison: 'erreur de saisie' });
    expect((await listPublishedCafes(db)).find((c) => c.id === 'k3')!.badges).toEqual([]);
    expect(await audits('cafe.institution_unset')).toHaveLength(1);
  });
});

describe('« Chouchou du coin » (requête)', () => {
  it('5 membres avec visite confirmée ou « j’aime » membre sur 90 jours : badge', async () => {
    for (const m of members.slice(0, 3)) await visit(m, 'k4', 'confirmed', daysAgo(10));
    for (const m of members.slice(2)) await db.insert(s.cafeLikes).values({ cafeId: 'k4', voter: `u:${m}`, createdAt: daysAgo(5) });
    expect(await popularCafeIds(db, now)).toEqual(new Set(['k4']));
  });

  it('visites déclarées, « j’aime » anonymes et signaux hors fenêtre ne comptent pas', async () => {
    for (const m of members.slice(0, 2)) await visit(m, 'k4', 'declared', daysAgo(10));
    for (const m of members.slice(2, 4)) await visit(m, 'k4', 'confirmed', daysAgo(120));
    await db.insert(s.cafeLikes).values([1, 2, 3, 4, 5].map((i) => ({ cafeId: 'k4', voter: `a:hash${i}`, createdAt: daysAgo(1) })));
    await visit('m5', 'k4', 'confirmed', daysAgo(1));
    expect((await popularCafeIds(db, now)).size).toBe(0);
  });

  it('retrait admin journalisé, puis rétabli', async () => {
    for (const m of members) await visit(m, 'k4', 'confirmed', daysAgo(1));
    await appliquer(db, 'cafe chouchou', { cafe: 'k4', valeur: 'non', raison: 'badge inadapté' });
    expect((await popularCafeIds(db, now)).size).toBe(0);
    await appliquer(db, 'cafe chouchou', { cafe: 'k4', valeur: 'oui', raison: 'retour' });
    expect(await popularCafeIds(db, now)).toEqual(new Set(['k4']));
    expect(await audits('cafe.popular_suppress')).toHaveLength(1);
  });
});
