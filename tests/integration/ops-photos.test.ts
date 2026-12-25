import { env } from 'cloudflare:workers';
import { reset } from 'cloudflare:test';
import { eq } from 'drizzle-orm';
import { beforeEach, describe, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { acceptContribution } from '../../src/domain/contribution-review';
import { deletePhoto, originalKey } from '../../src/domain/cafe-ops';
import { focus, getCafe, ogKey, photoUrl } from '../../src/domain/cafes';
import { annuler, execute, simulate, type Args } from '../../src/domain/ops/engine';
import { OPERATIONS } from '../../src/domain/ops/operations';
import { seedUser, seedWorld } from '../helpers/fixtures';

let db: Db;
beforeEach(async () => { await reset(); db = await seedWorld(3); });

const op = (name: string) => OPERATIONS.find((o) => o.name === name)!;
/** Simulation puis exécution, comme scripts/wc.ts. */
const go = async (name: string, args: Args) => { const { code } = await simulate(db, op(name), args); return execute(db, op(name), args, { channel: 'mac', code }); };
const undo = async (id: string) => { const { code } = await simulate(db, annuler, { id }); return execute(db, annuler, { id }, { channel: 'mac', code }); };
const hash = (c: string) => c.repeat(64);
const ADD: Args = { cafe: 'cafe-1', fichier: 'x.jpg', credit: 'Le café', droits: 'cafe', source: 'https://cafe.example/', empreinte: hash('a') };
const add = async (c: string, more: Args = {}) => String((await go('photo ajouter', { ...ADD, empreinte: hash(c), ...more })).apres[0].key.id);
const row = (id: string) => db.select().from(s.cafeMedia).where(eq(s.cafeMedia.id, id)).get();
const shown = async () => (await getCafe(db, 'liege', 'cafe-1'))!.photos;
const logs = () => db.select().from(s.auditLog);

describe('photos d’une fiche', () => {
  it('ajouter met la photo à la fin, ou en couverture ; relancer ne crée pas de doublon', async () => {
    const a = await add('a'), b = await add('b'), c = await add('c', { couverture: 'oui' });
    expect((await shown()).map((p) => p.key)).toEqual(await Promise.all([c, a, b].map(async (id) => (await row(id))!.r2Key)));
    expect(await row(a)).toMatchObject({ author: 'Le café', platform: 'transmise par le café', rights: 'cafe', altFr: expect.stringContaining('photo du café'), status: 'active', erased: false });
    const before = (await logs()).length;
    expect(await go('photo ajouter', ADD)).toMatchObject({ inchange: true });
    expect(await logs()).toHaveLength(before);
    expect(await db.select().from(s.cafeMedia)).toHaveLength(3);
  });

  it('refuse une photo sans droits, sans source, sans crédit, d’un membre, ou un fichier non préparé', async () => {
    const no = (more: Args, why: RegExp) => expect(simulate(db, op('photo ajouter'), { ...ADD, ...more })).rejects.toThrow(why);
    await no({ droits: undefined }, /Origine inconnue/);
    await no({ droits: 'toString' }, /Origine inconnue/);
    await no({ droits: 'membre' }, /proposition/);
    await no({ source: undefined }, /source/);
    await no({ source: 'http://cafe.example/' }, /https/);
    await no({ credit: ' ' }, /credit/);
    await no({ credit: 'Le café — Liège' }, /cadratin/);
    await no({ empreinte: undefined }, /non préparé/);
    expect((await simulate(db, op('photo ajouter'), { ...ADD, droits: 'quentin', source: undefined })).apres[0].row).toMatchObject({ source_url: 'https://wheres.coffee/', platform: "Where's Coffee?" });
  });

  it('ranger demande toutes les photos en ligne, une fois chacune, et s’annule', async () => {
    const [a, b, c] = [await add('a'), await add('b'), await add('c')];
    for (const photos of [`${a},${b}`, `${a},${b},${b}`, `${a},${b},autre`]) await expect(simulate(db, op('photo ordre'), { cafe: 'cafe-1', photos })).rejects.toThrow(/3 photos/);
    const { historique } = await go('photo ordre', { cafe: 'cafe-1', photos: `${c},${a},${b}` });
    const order = async () => (await db.select().from(s.cafeMedia).orderBy(s.cafeMedia.position)).map((m) => m.id);
    expect(await order()).toEqual([c, a, b]);
    await undo(historique!);
    expect(await order()).toEqual([a, b, c]);
  });

  it('cadrer change le rendu et le nom de l’image de partage, et rien pour les autres photos', async () => {
    const a = await add('a');
    const [plain] = await shown();
    expect(focus(plain)).toBeUndefined();
    await expect(simulate(db, op('photo cadrer'), { photo: a, x: '1.2', y: '0' })).rejects.toThrow(/0 à 1/);
    await expect(simulate(db, op('photo cadrer'), { photo: a, x: 'a', y: '0' })).rejects.toThrow(/0 à 1/);
    await go('photo cadrer', { photo: a, x: '0.254', y: '0' });
    const [p] = await shown();
    expect(focus(p)).toBe('object-position: 25% 0%');
    expect(ogKey(p.key, p.focal)).toMatch(/\.f25-0\.og\.jpg$/);
    expect(photoUrl(p, 'og')).not.toBe(photoUrl(plain, 'og'));
    expect(photoUrl(p, 640)).toBe(photoUrl(plain, 640));
  });

  it('masquer puis rétablir garde la place ; la suivante devient la couverture', async () => {
    const a = await add('a'), b = await add('b');
    expect((await simulate(db, op('photo masquer'), { photo: a })).effets.join()).toMatch(/couverture/);
    const { historique } = await go('photo masquer', { photo: a });
    expect((await shown())).toHaveLength(1);
    expect((await simulate(db, op('photo masquer'), { photo: b })).avertissements.join()).toMatch(/dernière photo/);
    await undo(historique!);
    expect((await shown())[0].key).toBe((await row(a))!.r2Key);
    await go('photo masquer', { photo: a });
    await expect(go('photo ajouter', ADD)).rejects.toThrow(/masquée/);
    await go('photo retablir', { photo: a });
    expect(await shown()).toHaveLength(2);
  });

  it('effacer demande une confirmation et ne se défait par aucun chemin', async () => {
    const a = await add('a');
    const hidden = (await go('photo masquer', { photo: a })).historique!;
    await expect(execute(db, op('photo effacer'), { photo: a }, { channel: 'mac' })).rejects.toThrow(/sensible/);
    const { historique } = await go('photo effacer', { photo: a });
    expect(await row(a)).toMatchObject({ status: 'removed', erased: true });
    await expect(undo(historique!)).rejects.toThrow(/pour de bon/);
    await expect(undo(hidden)).rejects.toThrow();
    await expect(go('photo retablir', { photo: a })).rejects.toThrow(/pour de bon/);
    await expect(go('photo ajouter', ADD)).rejects.toThrow(/pour de bon/);
  });

  it('photo d’un membre : son nom n’entre pas dans l’historique, et elle ne revient que par sa proposition', async () => {
    await seedUser(db, 'u1');
    await db.insert(s.cafeMedia).values({ id: 'm1', cafeId: 'k1', r2Key: 'cafes/k1/eclaireur-1.webp', sourceUrl: 'https://wheres.coffee/', author: 'Ana Secret', platform: 'membre', retrievedAt: new Date(0) });
    await expect(simulate(db, op('photo credit'), { photo: 'm1', credit: 'Autre' })).rejects.toThrow(/proposition/);
    const { historique } = await go('photo masquer', { photo: 'm1' });
    expect(JSON.stringify(await logs())).not.toContain('Ana Secret');
    await expect(undo(historique!)).rejects.toThrow(/proposition/);
    await expect(go('photo retablir', { photo: 'm1' })).rejects.toThrow(/proposition/);
  });

  it('une photo de membre effacée ne repasse pas par sa proposition', async () => {
    await seedUser(db, 'u1');
    await db.insert(s.cafeMedia).values({ id: 'm1', cafeId: 'k1', r2Key: 'cafes/k1/e.webp', sourceUrl: 'https://wheres.coffee/', author: 'Ana', platform: 'membre', retrievedAt: new Date(0), status: 'removed', erased: true });
    await db.insert(s.contributions).values({ id: 'c1', userId: 'u1', cafeId: 'k1', kind: 'photo', status: 'pending', payload: { kind: 'photo', use: 'gallery', credit: 'Ana' }, photoKey: 'contributions/u1/p', mediaId: 'm1', clientKey: 'x', createdAt: new Date() } as never);
    await env.MEDIA.put('contributions/u1/p', 'img'); await env.MEDIA.put('cafes/k1/e.webp', 'img');
    await expect(acceptContribution(db, env.MEDIA, 'c1', { source: 'vue sur place' }, true)).rejects.toThrow(/effacée pour de bon/);
    expect(await shown()).toHaveLength(0);
  });

  it('le nom donné par un gérant n’entre pas dans l’historique', async () => {
    await db.insert(s.cafeMedia).values({ id: 'm2', cafeId: 'k1', r2Key: 'cafes/k1/o.webp', sourceUrl: 'https://wheres.coffee/', author: 'Jo Gérant', platform: 'owner', retrievedAt: new Date(0) });
    await expect(simulate(db, op('photo credit'), { photo: 'm2', credit: 'Le café' })).rejects.toThrow(/gérant/);
  });

  it('rétablir une ancienne couverture ne déloge pas la nouvelle ; annuler un ajout refuse d’effacer un cadrage', async () => {
    const first = await go('photo ajouter', ADD), a = String(first.apres[0].key.id);
    await go('photo masquer', { photo: a });
    const c = await add('c', { couverture: 'oui' });
    await go('photo retablir', { photo: a });
    expect((await shown())[0].key).toBe((await row(c))!.r2Key);
    await go('photo cadrer', { photo: a, x: '0.5', y: '0.1' });
    await expect(undo(first.historique!)).rejects.toThrow(/a changé|plus récente/);
  });

  it('crédit : seulement ce qui est donné, annulable', async () => {
    const a = await add('a');
    await expect(simulate(db, op('photo credit'), { photo: a })).rejects.toThrow(/Rien à changer/);
    const { historique } = await go('photo credit', { photo: a, droits: 'publiee', source: 'https://www.instagram.com/p/1/' });
    expect(await row(a)).toMatchObject({ author: 'Le café', rights: 'publiee', platform: 'Instagram' });
    await undo(historique!);
    expect(await row(a)).toMatchObject({ rights: 'cafe', platform: 'transmise par le café', sourceUrl: 'https://cafe.example/' });
  });

  it('la suppression des fichiers prend tailles, partages de chaque cadrage et original, pas la photo voisine', async () => {
    const mine = ['cafes/k1/1.webp', 'cafes/k1/1.w320.webp', 'cafes/k1/1.og.jpg', 'cafes/k1/1.f25-0.og.jpg', originalKey('cafes/k1/1.webp')], other = ['cafes/k1/12.webp', 'originals/k1/12'];
    for (const k of [...mine, ...other]) await env.MEDIA.put(k, 'img');
    await deletePhoto(env.MEDIA, 'cafes/k1/1.webp');
    expect((await env.MEDIA.list()).objects.map((o) => o.key).sort()).toEqual(other.sort());
  });
});
