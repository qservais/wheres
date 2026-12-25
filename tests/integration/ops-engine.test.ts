import { env } from 'cloudflare:workers';
import { reset } from 'cloudflare:test';
import { and, eq, sql } from 'drizzle-orm';
import { beforeEach, describe, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { cafeChamp, cafeStatut } from '../../src/domain/ops/cafes';
import { annuler, confirmed, execute, history, simulate, type Args, type Operation, type Patch } from '../../src/domain/ops/engine';
import { seedUser, seedWorld } from '../helpers/fixtures';
import { SEED_GUARD } from '../../scripts/seed-liege.mjs';

let db: Db;
beforeEach(async () => { await reset(); db = await seedWorld(3); });

const TABLES = ['cafes', 'collection_items', 'audit_log', 'opening_hours'];
const snapshot = async () => JSON.stringify(await Promise.all(TABLES.map((t) => db.all(sql`SELECT * FROM ${sql.identifier(t)} ORDER BY 1, 2, 3`))));
const cafe = (id = 'k1') => db.get<Record<string, unknown>>(sql`SELECT * FROM cafes WHERE id = ${id}`);
const setCafe = (id: string, v: Partial<typeof s.cafes.$inferInsert>) => db.update(s.cafes).set(v).where(eq(s.cafes.id, id));
const logs = () => db.select().from(s.auditLog);
const SITE: Args = { cafe: 'cafe-1', champ: 'site', valeur: 'https://cafe.example/' };
const CLOSE: Args = { cafe: 'cafe-1', statut: 'closed' };
const mac = { channel: 'mac' as const };
const undo = async (id: string) => { const a = { id }, sim = await simulate(db, annuler, a); return execute(db, annuler, a, { ...mac, code: sim.code }); };
const op = (patches: Patch[], before?: () => Promise<unknown>): Operation => ({ name: 'essai', usage: '', options: [], sensitive: false, plan: async () => { await before?.(); return { action: 'essai', entity: 'cafe', held: false, entityId: 'k1', title: '', patches }; } });

describe('moteur d’opérations', () => {
  it('simuler n’écrit rien ; appliquer change et journalise ; rejouer ne change rien', async () => {
    const before = await snapshot();
    const sim = await simulate(db, cafeChamp, SITE);
    expect(sim).toMatchObject({ applique: false, sensible: false, inchange: false, pages: ['/fr/belgique/liege/cafe-1/'], apres: [{ row: { website: 'https://cafe.example/' } }] });
    expect(sim.code).toBeUndefined();
    expect(await snapshot()).toBe(before);
    const done = await execute(db, cafeChamp, SITE, mac);
    expect((await cafe())!.website).toBe('https://cafe.example/');
    expect(await logs()).toMatchObject([{ id: done.historique, actorId: 'claude-ops', action: 'cafe.set_field', entityId: 'k1', channel: 'mac', before: [{ row: { website: null } }] }]);
    const after = await snapshot();
    expect(await execute(db, cafeChamp, SITE, mac)).toMatchObject({ inchange: true, applique: false });
    expect(await snapshot()).toBe(after);
  });

  it('annuler rend l’état exact, une seule fois, et s’annule à son tour', async () => {
    const was = await cafe();
    const { historique } = await execute(db, cafeChamp, SITE, mac);
    const back = await undo(historique!);
    expect({ ...await cafe(), updated_at: 0 }).toEqual({ ...was, updated_at: 0 });
    await expect(undo(historique!)).rejects.toThrow(/déjà annulée/);
    await undo(back.historique!);
    expect((await cafe())!.website).toBe('https://cafe.example/');
    expect((await history(db, { cafe: 'cafe-1', limit: 20 })).filter((h) => h.annulable)).toHaveLength(1);
  });

  it('annuler refuse d’écraser un changement plus récent, et une ligne sans état d’avant', async () => {
    const { historique } = await execute(db, cafeChamp, SITE, mac);
    await setCafe('k1', { website: 'https://gerant.example/' });
    await expect(undo(historique!)).rejects.toThrow(/a changé depuis/);
    expect((await cafe())!.website).toBe('https://gerant.example/');
    await db.insert(s.auditLog).values({ id: 'vieux', actorId: 'x', action: 'cafe.set_quartier', entity: 'cafe', entityId: 'k1', createdAt: new Date() });
    await expect(undo('vieux')).rejects.toThrow(/ne s’annule pas/);
  });

  it('opération sensible : refusée sans code, avec un code périmé, d’une autre demande ou déjà servi', async () => {
    const start = await snapshot();
    await expect(execute(db, cafeStatut, CLOSE, mac)).rejects.toThrow(/sensible/);
    const { code } = await simulate(db, cafeStatut, CLOSE);
    await expect(execute(db, cafeStatut, { ...CLOSE, statut: 'temp_closed' }, { ...mac, code })).rejects.toThrow(/ne correspond pas/);
    await expect(execute(db, cafeStatut, { ...CLOSE, cafe: 'cafe-2' }, { ...mac, code })).rejects.toThrow(/ne correspond pas/);
    expect(await snapshot()).toBe(start);
    await setCafe('k1', { status: 'temp_closed' });
    await expect(execute(db, cafeStatut, CLOSE, { ...mac, code })).rejects.toThrow(/ne correspond pas/);
    await setCafe('k1', { status: 'published' });
    const { historique } = await execute(db, cafeStatut, CLOSE, { ...mac, code });
    await expect(execute(db, annuler, { id: historique }, mac)).rejects.toThrow(/sensible/); // l'annulation l'est aussi
    await undo(historique!);
    await expect(execute(db, cafeStatut, CLOSE, { ...mac, code })).rejects.toThrow(/déjà servi/);
    expect((await cafe())!.status).toBe('published');
  });

  it('fermer retire le café de la sélection, annuler l’y remet ; la première publication reste', async () => {
    const inside = async () => (await db.select().from(s.collectionItems)).map((i) => i.cafeId).sort();
    const { historique } = await execute(db, cafeStatut, CLOSE, { ...mac, confirmed: true });
    expect(await inside()).toEqual(['k2', 'k3']);
    await undo(historique!);
    expect([await inside(), (await cafe())!.status]).toEqual([['k1', 'k2', 'k3'], 'published']);
    await setCafe('k2', { status: 'draft', guidePublishedAt: null });
    await db.delete(s.collectionItems).where(eq(s.collectionItems.cafeId, 'k2'));
    const p = { cafe: 'cafe-2', statut: 'published' };
    expect((await simulate(db, cafeStatut, p)).avertissements).toEqual(['Aucune photo.', 'Aucun horaire.', 'Aucun texte.', 'Aucun quartier.']);
    const pub = await execute(db, cafeStatut, p, { ...mac, confirmed: true });
    await undo(pub.historique!);
    expect([(await cafe('k2'))!.status, typeof (await cafe('k2'))!.guide_published_at, await inside()]).toEqual(['draft', 'number', ['k1', 'k3']]);
  });

  it('un changement glissé entre la lecture et l’écriture fait tout refuser, sans trace', async () => {
    const patches: Patch[] = [
      { table: 'cafes', key: { id: 'k2' }, before: { website: null }, after: { website: 'https://b.example/' } },
      { table: 'cafes', key: { id: 'k1' }, before: { website: null }, after: { website: 'https://a.example/' } },
    ];
    await expect(execute(db, op(patches, () => setCafe('k1', { website: 'https://autre.example/' })), {}, mac)).rejects.toThrow(/entre-temps/);
    expect([(await cafe('k2'))!.website, (await cafe())!.website, await logs()]).toEqual([null, 'https://autre.example/', []]);
    const there: Patch[] = [{ table: 'collection_items', key: { collection_id: 'ref-lg', version: 1, cafe_id: 'k3' }, before: null, after: {} }];
    await expect(execute(db, op(there), {}, mac)).rejects.toThrow(/entre-temps/); // la ligne à créer existe déjà
  });

  it('deux envois en même temps : un seul passe', async () => {
    const { code } = await simulate(db, cafeStatut, CLOSE);
    const res = await Promise.allSettled([1, 2].map(() => execute(db, cafeStatut, CLOSE, { ...mac, code })));
    expect(res.filter((r) => r.status === 'fulfilled' && r.value.applique)).toHaveLength(1);
    expect(await logs()).toHaveLength(1);
  });

  it('une panne au milieu ne laisse ni changement ni trace', async () => {
    const before = await snapshot();
    const bad: Patch[] = [
      { table: 'cafes', key: { id: 'k1' }, before: { website: null }, after: { website: 'https://a.example/' } },
      { table: 'cafes', key: { id: 'k2' }, before: { status: 'published' }, after: { status: 'inconnu' } },
    ];
    await expect(execute(db, op(bad), {}, mac)).rejects.toThrow();
    expect(await snapshot()).toBe(before);
  });

  it('n’écrit jamais dans une table de membres, et tient 300 lignes en une fois', async () => {
    for (const table of ['user', 'visits', 'woffee_ledger', 'user_badges', 'audit_log']) await expect(execute(db, op([{ table, key: { id: 'x' }, before: null, after: {} }]), {}, mac)).rejects.toThrow(/Table interdite/);
    const rows: Patch[] = Array.from({ length: 300 }, (_, i) => ({ table: 'opening_hours', key: { cafe_id: 'k1', weekday: i % 7, opens: `${String(i % 24).padStart(2, '0')}:${String(i % 60).padStart(2, '0')}` }, before: null, after: { closes: '23:59', source: 'x', verified_at: 1 } }));
    const { historique } = await execute(db, op(rows), {}, mac);
    expect(await db.select().from(s.openingHours)).toHaveLength(300);
    await undo(historique!);
    expect(await db.select().from(s.openingHours)).toHaveLength(0);
  });

  it('un gérant arrivé, ou parti, entre la préparation et l’écriture fait tout refuser, sans trace', async () => {
    await seedUser(db, 'own');
    const arrive = () => db.insert(s.businessManagers).values({ cafeId: 'k1', userId: 'own', grantedAt: new Date() });
    const between = (o: Operation, then: () => Promise<unknown>): Operation => ({ ...o, plan: async (...a) => { const p = await o.plan(...a); await then(); return p; } });
    const before = await snapshot();
    await expect(execute(db, between(cafeChamp, arrive), SITE, mac)).rejects.toThrow(/entre-temps/);
    expect(await snapshot()).toBe(before);
    const left = () => db.update(s.businessManagers).set({ revokedAt: new Date() });
    await expect(execute(db, between(cafeStatut, left), CLOSE, { ...mac, confirmed: true })).rejects.toThrow(/entre-temps/);
    expect(await snapshot()).toBe(before);
    const { historique } = await execute(db, cafeChamp, SITE, mac);
    await db.delete(s.businessManagers);
    await expect(execute(db, between(annuler, arrive), { id: historique }, mac)).rejects.toThrow(/entre-temps/);
    expect((await cafe())!.website).toBe('https://cafe.example/');
    await db.delete(s.businessManagers);
    await expect(execute(db, { ...cafeChamp, plan: async (...a) => ({ ...await cafeChamp.plan(...a), held: undefined }) }, { ...SITE, valeur: '' }, mac)).rejects.toThrow(/tenue par un gérant/);
  });

  it('annulation déjà sensible : un gérant arrivé ou parti après la simulation rend le code caduc', async () => {
    await seedUser(db, 'own');
    const { historique } = await execute(db, cafeStatut, CLOSE, { ...mac, confirmed: true }), a = { id: historique };
    const free = await simulate(db, annuler, a);
    expect(free).toMatchObject({ sensible: true, avertissements: [] });
    await db.insert(s.businessManagers).values({ cafeId: 'k1', userId: 'own', grantedAt: new Date() });
    const before = await snapshot();
    await expect(execute(db, annuler, a, { ...mac, code: free.code })).rejects.toThrow(/ne correspond pas/);
    const held = await simulate(db, annuler, a);
    expect(held).toMatchObject({ sensible: true, avertissements: [expect.stringContaining('gérant')] });
    await db.update(s.businessManagers).set({ revokedAt: new Date() });
    await expect(execute(db, annuler, a, { ...mac, code: held.code })).rejects.toThrow(/ne correspond pas/);
    expect(await snapshot()).toBe(before);
    // Sans l'avertissement, la présence du gérant suffit à changer le code.
    const mute = (h: boolean): Operation => ({ ...annuler, plan: async (...x) => ({ ...await annuler.plan(...x), held: h, warnings: [] }) });
    const { code } = await simulate(db, mute(false), a);
    await expect(execute(db, mute(true), a, { ...mac, code })).rejects.toThrow(/ne correspond pas/);
    expect((await execute(db, annuler, a, { ...mac, code: free.code })).applique).toBe(true); // tout est revenu comme à la simulation
  });

  it('commande hors moteur : rien sans code, rien si l’état ou la demande a changé', async () => {
    let state = { role: 'user' }, done = 0;
    const go = (code?: string, asked: unknown = ['set-role', { role: 'admin', env: 'prod' }]) => confirmed(asked, code, async () => state, async () => { done += 1; return 'fait'; });
    const seen = await go() as { code: string };
    expect([seen, done]).toEqual([{ montre: state, sensible: true, applique: false, code: expect.stringMatching(/^[0-9a-f]{4}-[0-9a-f]{8}$/) }, 0]);
    await expect(go('0000-00000000')).rejects.toThrow(/ne correspond pas/);
    await expect(go(seen.code, ['set-role', { role: 'admin', env: 'dev' }])).rejects.toThrow(/ne correspond pas/);
    state = { role: 'editor' };
    await expect(go(seen.code)).rejects.toThrow(/ne correspond pas/);
    state = { role: 'user' };
    expect([done, await go(seen.code), done]).toEqual([0, 'fait', 1]);
  });

  it('café tenu par son gérant : même un champ demande une confirmation', async () => {
    await seedUser(db, 'own');
    await db.insert(s.businessManagers).values({ cafeId: 'k1', userId: 'own', grantedAt: new Date() });
    const sim = await simulate(db, cafeChamp, SITE);
    expect(sim).toMatchObject({ sensible: true, avertissements: [expect.stringContaining('gérant')] });
    await expect(execute(db, cafeChamp, SITE, mac)).rejects.toThrow(/sensible/);
    expect((await execute(db, cafeChamp, SITE, { ...mac, code: sim.code })).applique).toBe(true);
    // Le gérant part ensuite : l'annulation reste sensible, comme l'opération.
    await db.update(s.businessManagers).set({ revokedAt: new Date() }).where(and(eq(s.businessManagers.cafeId, 'k1'), eq(s.businessManagers.userId, 'own')));
    expect((await simulate(db, annuler, { id: (await logs())[0].id })).sensible).toBe(true);
  });

  it('un gérant arrivé depuis rend sensible l’annulation d’une opération simple', async () => {
    const { historique } = await execute(db, cafeChamp, SITE, mac);
    await seedUser(db, 'own');
    await db.insert(s.businessManagers).values({ cafeId: 'k1', userId: 'own', grantedAt: new Date() });
    await expect(execute(db, annuler, { id: historique }, mac)).rejects.toThrow(/sensible/);
  });

  it('le code ne vaut ni pour une autre base, ni après l’arrivée d’un gérant ; un code inventé est refusé même pour une opération simple', async () => {
    const { code } = await simulate(db, cafeStatut, CLOSE, 'dev');
    await expect(execute(db, cafeStatut, CLOSE, { ...mac, code, target: 'prod' })).rejects.toThrow(/ne correspond pas/);
    await expect(execute(db, cafeChamp, SITE, { ...mac, code: '0000-00000000' })).rejects.toThrow(/ne correspond pas/);
    await seedUser(db, 'own');
    await db.insert(s.businessManagers).values({ cafeId: 'k1', userId: 'own', grantedAt: new Date() });
    await expect(execute(db, cafeStatut, CLOSE, { ...mac, code, target: 'dev' })).rejects.toThrow(/ne correspond pas/);
    expect(await logs()).toHaveLength(0);
  });

  it('annuler refuse quand une opération plus récente a remis la même valeur, sauf si elle est annulée', async () => {
    const at = (n: number) => new Date(Date.now() + n * 1000), site = (v: string) => ({ ...SITE, valeur: `https://${v}.example/` });
    const a = await execute(db, cafeChamp, site('a'), mac, at(1)), b = await execute(db, cafeChamp, site('b'), mac, at(2)), c = await execute(db, cafeChamp, site('a'), mac, at(3));
    await execute(db, cafeChamp, { ...SITE, champ: 'telephone', valeur: '+32 4 000 00 00' }, mac, at(4)); // une autre donnée ne gêne pas
    await expect(execute(db, annuler, { id: a.historique }, mac, at(5))).rejects.toThrow(/plus récente/);
    for (const [i, x] of [c, b, a].entries()) await execute(db, annuler, { id: x.historique }, mac, at(6 + i));
    expect((await cafe())!.website).toBeNull();
  });

  it('valeurs refusées : champ inconnu, lien, texte vide, statut, café', async () => {
    for (const a of [{ champ: 'constructor' }, { champ: 'couleur' }, { valeur: 'http://x.example' }, { valeur: undefined }, { champ: 'texte', valeur: '' }, { cafe: 'absent' }]) await expect(simulate(db, cafeChamp, { ...SITE, ...a })).rejects.toThrow();
    await expect(simulate(db, cafeStatut, { ...CLOSE, statut: 'open' })).rejects.toThrow(/invalide/);
  });

  it('le seed s’arrête sur une base déjà gérée', async () => {
    const guard = SEED_GUARD.split('\n')[1];
    await env.DB.prepare(guard).run();
    await execute(db, cafeChamp, SITE, mac);
    await expect(env.DB.prepare(guard).run()).rejects.toThrow(/JSON/i);
  });
});
