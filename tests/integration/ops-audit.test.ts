import { reset } from 'cloudflare:test';
import { eq } from 'drizzle-orm';
import { beforeEach, describe, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { actions, anomalies, controler, ignorer } from '../../src/domain/ops/controle';
import { heureLocale } from '../../src/lib/heure-ville';
import { feries } from '../../src/lib/jours-feries';
import { annuler, execute, history } from '../../src/domain/ops/engine';
import { LIEGE, NOW, seedUser, seedWorld } from '../helpers/fixtures';

const T = new Date('2026-12-20T10:00:00Z');
let db: Db;
beforeEach(async () => { await reset(); db = await seedWorld(3); });
const cles = async (type: string, at = T) => (await anomalies(db, at)).filter((a) => a.type === type).map((a) => a.cle);
const hours = (cafeId: string, weekday: number, verifiedAt = T) => db.insert(s.openingHours).values({ cafeId, weekday, opens: '08:00', closes: '18:00', source: 'x', verifiedAt });

describe('contrôle qualité', () => {
  it('jours fériés belges, Pâques comprise', () => {
    expect(feries(2026).map(([d]) => d)).toEqual(expect.arrayContaining(['2026-04-06', '2026-05-14', '2026-05-25', '2026-12-25']));
    expect(feries(2027).map(([d]) => d)).toContain('2027-03-29');
  });
  it('horaires : absents, anciens après 90 jours, et férié seulement pour un café ouvert ce jour-là', async () => {
    await hours('k1', 4); await hours('k2', 0, new Date(+T - 91 * 86_400_000));
    expect(await cles('horaires-absents')).toEqual(['horaires-absents:cafe-3']);
    expect(await cles('horaires-anciens')).toEqual(['horaires-anciens:cafe-2']);
    // Le 25 décembre 2026 est un vendredi, le 1er janvier 2027 aussi.
    expect(await cles('ferie')).toEqual(['ferie:2026-12-25:cafe-1', 'ferie:2027-01-01:cafe-1']);
    await db.insert(s.openingExceptions).values({ id: 'e', cafeId: 'k1', date: '2026-12-25', closed: true, source: 'x', status: 'approved' });
    expect(await cles('ferie')).toEqual(['ferie:2027-01-01:cafe-1']);
  });
  it('position, sélection, brouillon ancien et doublon hors enseigne', async () => {
    expect(await cles('selection')).toEqual([]);
    await db.update(s.cafes).set({ lat: LIEGE.lat + 1 }).where(eq(s.cafes.id, 'k1'));
    await db.update(s.cafes).set({ status: 'draft', createdAt: new Date(+T - 15 * 86_400_000) }).where(eq(s.cafes.id, 'k3'));
    expect(await cles('position')).toEqual(['position:cafe-1']);
    expect(await cles('brouillon')).toEqual(['brouillon:cafe-3']);
    expect((await anomalies(db, T)).find((a) => a.type === 'selection')?.preuve).toContain('en trop cafe-3');
    await db.update(s.cafes).set({ phone: '+32 4 111 22 33' });
    expect(await cles('doublon')).toEqual(['doublon:cafe-1+cafe-2']);
    await db.insert(s.cafeGroups).values({ id: 'g', cityId: 'lg', slug: 'g', name: 'G', createdAt: NOW });
    await db.insert(s.cafeGroupMembers).values([{ cafeId: 'k1', groupId: 'g' }, { cafeId: 'k2', groupId: 'g' }]);
    expect(await cles('doublon')).toEqual([]);
  });
  it('fuseau oublié hors de Belgique, ou mal écrit : signalé, et la page tient debout', async () => {
    expect(await cles('fuseau')).toEqual([]);
    await db.insert(s.countries).values({ id: 'gb', slug: 'angleterre', nameFr: 'Angleterre', currency: 'GBP' });
    await db.insert(s.cities).values({ id: 'ldn', countryId: 'gb', slug: 'londres', nameFr: 'Londres', lat: 51.5, lon: -0.12, status: 'draft', updatedAt: T } as typeof s.cities.$inferInsert);
    expect(await cles('fuseau')).toEqual(['fuseau:londres']);
    await db.update(s.cities).set({ timezone: 'Europe/London' }).where(eq(s.cities.id, 'ldn'));
    expect(await cles('fuseau')).toEqual([]);
    await db.update(s.cities).set({ timezone: 'Europe/Londres' }).where(eq(s.cities.id, 'ldn'));
    expect(await cles('fuseau')).toEqual(['fuseau:londres']);
    expect(heureLocale(T, 'Europe/Londres')).toBe(heureLocale(T));
  });
  it('aucun membre ne sort, et un signalement attend une réponse', async () => {
    await seedUser(db, 'secret-id');
    await db.insert(s.reviews).values({ id: 'r1', cafeId: 'k1', userId: 'secret-id', body: 'mot privé', status: 'hidden', createdAt: NOW, updatedAt: NOW });
    const list = await anomalies(db, T);
    expect(list.find((a) => a.type === 'signalement')).toMatchObject({ rang: 2, cle: 'signalement:r1' });
    expect(JSON.stringify(list)).not.toMatch(/secret-id|mot privé/);
  });
  it('ignorer garde une raison, revient si la donnée change, et s’annule', async () => {
    const cle = 'code-postal:cafe-1', has = async () => (await controler(db, T)).anomalies.some((a) => a.cle === cle);
    await db.update(s.cafes).set({ postalCode: null }).where(eq(s.cafes.id, 'k1'));
    expect(await has()).toBe(true);
    const run = () => execute(db, ignorer, { cle, raison: 'pas de code' }, { channel: 'mac' }, T), done = await run();
    expect(done).toMatchObject({ applique: true });
    expect(await has()).toBe(false);
    await expect(run()).rejects.toThrow('Déjà ignorée.');
    await db.update(s.cafes).set({ postalCode: 'B-40' }).where(eq(s.cafes.id, 'k1'));
    expect(await has()).toBe(true);
    await db.update(s.cafes).set({ postalCode: null }).where(eq(s.cafes.id, 'k1'));
    const undo = await execute(db, annuler, { id: done.historique! }, { channel: 'mac' }, T);
    expect(undo).toMatchObject({ applique: true });
    expect(await has()).toBe(true);
    await execute(db, annuler, { id: undo.historique! }, { channel: 'mac' }, T);
    expect(await has()).toBe(false); // annuler l'annulation : acceptée à nouveau
    expect((await history(db, { limit: 10 })).find((r) => r.id === done.historique)).toMatchObject({ detail: { raison: 'pas de code' } });
    await expect(execute(db, ignorer, { cle: 'lien:rien:site', raison: 'x' }, { channel: 'mac' }, T)).rejects.toThrow('Aucune anomalie');
  });
  it('les actions suivent le rang, puis l’effort', () => {
    const a = (type: string, rang: 1 | 4, cle: string) => ({ cle: `${type}:${cle}`, type, rang, preuve: '' });
    expect(actions([a('sans-photo', 4, 'a'), a('photo-incomplete', 4, 'b'), a('position', 1, 'c')]).map((x) => x.type)).toEqual(['position', 'photo-incomplete', 'sans-photo']);
  });
});
