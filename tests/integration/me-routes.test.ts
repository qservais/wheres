import { env } from 'cloudflare:workers';
import { eq } from 'drizzle-orm';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { evaluateBadges } from '../../src/domain/badges';
import { GET as detail } from '../../src/pages/api/cafes/[city]/[cafe].json';
import { GET as bons } from '../../src/pages/api/me/bons';
import { GET as favorites } from '../../src/pages/api/me/favorites';
import { GET as moi } from '../../src/pages/api/me/index';
import { GET as journal } from '../../src/pages/api/me/journal';
import { GET as passport } from '../../src/pages/api/me/passport';
import { GET as shop } from '../../src/pages/api/me/shop';
import { SCC, SECRET_STICKERS } from '../../src/secret/scc/catalog';
import { secretExplanation, secretLabel } from '../../src/secret/scc/i18n';
import { apiCtx, seedUser, seedWorld } from '../helpers/fixtures';

const DAY = 864e5, now = new Date(), soon = new Date(+now + 3 * DAY), later = new Date(+now + 20 * DAY), past = new Date(+now - DAY);
const day = (n: number) => new Date(+now - n * DAY).toISOString().slice(0, 10);
const ROUTES = { moi: [moi, ''], passport: [passport, ''], shop: [shop, ''], bons: [bons, '?cafeId=k1'], favorites: [favorites, ''], journal: [journal, '?cafeId=k1'] } as const;
type User = Awaited<ReturnType<typeof seedUser>>;
let db: Db, ada: User, zoe: User, vide: User;
const call = async (name: keyof typeof ROUTES, user?: User, query: string = ROUTES[name][1]) => {
  const res = await (ROUTES[name][0] as (c: unknown) => Promise<Response>)(apiCtx(new Request(`https://wheres.coffee/api/me/${query}`), user));
  return { res, body: await res.json() as any };
};
const SECRETS = Object.values(SCC).flatMap((id) => [id, SECRET_STICKERS[id].name, SECRET_STICKERS[id].message, secretLabel(id, 'fr'), secretExplanation(id, 'fr')]).filter((x): x is string => !!x);

beforeEach(async () => {
  db = await seedWorld(12);
  await db.delete(s.offers); await db.delete(s.user); // la base de test est commune au fichier ; le reste suit en cascade
  [ada, zoe, vide] = await Promise.all([seedUser(db, 'ada'), seedUser(db, 'zoe'), seedUser(db, 'vide')]);
  const v = { confirmation: 'declared' as const, createdAt: now };
  await db.insert(s.visits).values([
    { ...v, id: 'v1', userId: 'ada', cafeId: 'k1', visitedOn: day(2), confirmation: 'confirmed', confirmedAt: new Date(+now - 2 * DAY), notePrivate: 'NOTE-ADA', photoR2Key: 'visites/ada/cle-privee', drink: 'filtre' as never },
    { ...v, id: 'v2', userId: 'ada', cafeId: 'k1', visitedOn: '2025-03-01', retro: 'month' },
    { ...v, id: 'v3', userId: 'ada', cafeId: 'k2', visitedOn: day(0), retro: 'unknown' },
    { ...v, id: 'v4', userId: 'zoe', cafeId: 'k1', visitedOn: day(1), notePrivate: 'NOTE-ZOE' },
  ]);
  await db.insert(s.favorites).values([{ userId: 'ada', cafeId: 'k1', createdAt: now }, { userId: 'ada', cafeId: 'k5', createdAt: now }, { userId: 'zoe', cafeId: 'k7', createdAt: now }]);
  const o = { stock: 5, status: 'active' as const };
  await db.insert(s.offers).values([
    { ...o, id: 'libre', cafeId: 'k1', title: '-5 % sur ta commande', cost: 100, endsAt: later, counterCode: 'COMPTOIR5' },
    { ...o, id: 'reglee', cafeId: 'k1', title: 'Un filtre offert', cost: 130, validityDays: 30, cooldownDays: 30 },
    { ...o, id: 'epuisee', cafeId: 'k2', title: 'Un cookie', cost: 10, stock: 0 },
  ]);
  const r = { userId: 'ada', createdAt: now };
  await db.insert(s.redemptions).values([
    { ...r, id: 'actif', offerId: 'libre', code: 'AAAA-1111' },
    { ...r, id: 'bientot', offerId: 'reglee', code: 'BBBB-2222', title: 'Un filtre offert', expiresAt: soon, againAt: later },
    { ...r, id: 'expire', offerId: 'reglee', code: 'CCCC-3333', title: 'Un filtre offert', expiresAt: past },
    { ...r, id: 'utilise', offerId: 'libre', code: 'DDDD-4444', usedAt: past },
    { ...r, id: 'dezoe', offerId: 'epuisee', userId: 'zoe', code: 'EEEE-5555' },
  ]);
  await db.insert(s.woffeeLedger).values([{ id: 'l1', userId: 'ada', amount: 200, reason: 'visit', ref: 'x', createdAt: now }, { id: 'l2', userId: 'zoe', amount: 888777, reason: 'visit', ref: 'x', createdAt: now }]);
  await db.insert(s.stickerPurchases).values({ userId: 'ada', stickerId: 'premium-solo', createdAt: now });
});

const names = Object.keys(ROUTES) as (keyof typeof ROUTES)[];
describe('lectures de membre (/api/me/)', () => {
  it.each(names)('%s : invité en 200, signedIn faux et rien d’un membre ; réponses privées', async (name) => {
    const { res, body } = await call(name);
    expect(res.status).toBe(200);
    expect(res.headers.get('cache-control')).toBe('private, no-store');
    if (name === 'shop') expect(body).toMatchObject({ signedIn: false, woffees: null, bons: [] }); else expect(body).toEqual({ signedIn: false });
    expect((await call(name, ada)).res.headers.get('cache-control')).toBe('private, no-store');
  });

  it.each(names)('%s : un GET n’écrit rien, même quand un sticker est mérité', async (name) => {
    const dump = async () => {
      const { results } = await env.DB.prepare("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE '\\_cf%' ESCAPE '\\' AND name NOT LIKE 'sqlite%'").all<{ name: string }>();
      expect(results.length).toBeGreaterThan(20);
      return Object.fromEntries(await Promise.all(results.map(async (t) => [t.name, (await env.DB.prepare(`SELECT * FROM "${t.name}"`).all()).results])));
    };
    const before = await dump();
    for (const u of [ada, zoe, vide, undefined]) await call(name, u);
    expect(await dump()).toEqual(before);
    if (name === 'passport') expect((await call(name, ada)).body.pending).toBe(true);
  });

  it.each(names)('%s : ni code de bon, ni clé de photo, ni donnée d’un autre membre ; la note seulement dans le journal', async (name) => {
    const text = JSON.stringify((await call(name, ada)).body);
    for (const x of ['AAAA-1111', 'BBBB-2222', 'CCCC-3333', 'DDDD-4444', 'EEEE-5555', 'COMPTOIR5', 'cle-privee', 'NOTE-ZOE', 'dezoe', 'v4', '888777', 'zoe', '@example.com']) expect(text, x).not.toContain(x);
    expect(text.includes('NOTE-ADA')).toBe(name === 'journal');
  });

  it.each(names)('%s : un sticker secret pas obtenu ne dit ni nom, ni règle, ni dessin', async (name) => {
    for (const u of [ada, vide, undefined]) { const text = JSON.stringify((await call(name, u)).body); for (const x of SECRETS) expect(text, x).not.toContain(JSON.stringify(x).slice(1, -1)); }
  });

  it('nombre de requêtes en base, par route (invité, membre)', async () => {
    const spy = vi.spyOn(env.DB, 'prepare'), n: Record<string, [number, number]> = {};
    for (const name of names) { spy.mockClear(); await call(name); const guest = spy.mock.calls.length; spy.mockClear(); await call(name, ada); n[name] = [guest, spy.mock.calls.length]; }
    spy.mockRestore();
    expect(n).toEqual({ moi: [0, 16], passport: [0, 17], shop: [1, 4], bons: [0, 1], favorites: [0, 2], journal: [0, 2] });
  });
});

describe('Moi', () => {
  it('membre : nom, solde, droits, compteurs', async () => {
    await db.insert(s.businessManagers).values({ userId: 'ada', cafeId: 'k3', grantedAt: now } as never);
    expect((await call('moi', ada)).body).toMatchObject({ signedIn: true, name: 'ada', initial: 'A', image: null, woffees: 200, profileUrl: null, manager: true, admin: false, counts: { passages: 3, cafes: 2, toVisit: 1, friendRequests: 0, gestion: 0 } });
    expect((await call('moi', { ...zoe, role: 'admin' })).body).toMatchObject({ admin: true, manager: false });
  });
  it('membre sans rien : des zéros, jamais de champ absent', async () => {
    expect((await call('moi', vide)).body.counts).toEqual({ passages: 0, cafes: 0, stickers: 0, toVisit: 0, friendRequests: 0, gestion: 0 });
  });
});

describe('Passeport', () => {
  it('membre : ville, passages datés sans note, objectifs, sticker acheté, série, quête', async () => {
    const { body } = await call('passport', ada);
    expect(body).toMatchObject({ woffees: 200, counts: { cafes: 2, cities: 1 }, activeCity: 'liege', cities: [{ slug: 'liege', cafes: 2, discovered: true, complete: false, progress: { current: 2, target: 12, hint: 'Encore 10 cafés à découvrir.' }, firstDay: null }] });
    expect(body.recent).toEqual([expect.objectContaining({ id: 'v1', day: day(2), status: 'confirmed', cafe: { id: 'k1', slug: 'cafe-1', name: 'Café 1', citySlug: 'liege', cityName: 'Liège', countrySlug: 'belgique' } }), expect.objectContaining({ id: 'v2', day: '2025-03', status: 'souvenir' })]);
    expect(body.stickers).toEqual([expect.objectContaining({ id: 'boutique:premium-solo', name: 'Solo', art: '/brand/stickers/png/premium/premium-solo.png' })]);
    expect(body.goals.find((g: any) => g.id === 'bronze:liege')).toMatchObject({ name: 'Liège · Bronze', current: 2, target: 5, href: '/fr/belgique/liege/?nonvisites=1#toutes' });
    expect(body.streak).toHaveProperty('weeks');
    expect(body.quest).toMatchObject({ done: false, woffees: 20 });
  });
  it('sticker secret obtenu : nommé, compté, et rien des autres', async () => {
    await db.insert(s.secretStickers).values({ userId: 'ada', stickerId: SCC.zigzag, awardedAt: now });
    const { body } = await call('passport', ada), got = body.stickers.filter((x: any) => x.family === 'secret');
    expect(got).toEqual([expect.objectContaining({ id: SCC.zigzag, art: `/api/scc/${SCC.zigzag}.svg`, seen: false })]);
    expect(body.counts.stickers).toBe(2);
    expect((await db.select().from(s.secretStickers))[0].seenAt).toBeNull(); // la révélation reste à faire
    await db.update(s.secretStickers).set({ seenAt: now });
    expect((await call('passport', ada)).body.stickers.every((x: any) => x.seen)).toBe(true);
    const others = Object.values(SCC).filter((id) => id !== SCC.zigzag);
    for (const id of others) expect(JSON.stringify(body)).not.toContain(id);
  });
  it('une fois attribué ailleurs, plus rien n’attend ; membre sans rien : listes vides', async () => {
    await evaluateBadges(db, 'ada');
    const { body } = await call('passport', ada);
    expect(body.pending).toBe(false);
    expect(body.stickers.length).toBeGreaterThan(1);
    expect((await call('passport', vide)).body).toMatchObject({ counts: { cafes: 0, cities: 0, stickers: 0 }, recent: [], stickers: [], next: null, streak: { weeks: 0, thisWeek: false } });
  });
});

describe('Boutique et bons', () => {
  it('membre : bons actifs d’abord, sans code ; état de chaque offre et de chaque sticker', async () => {
    const { body } = await call('shop', ada);
    expect(body.bons.slice(0, 2).map((b: any) => b.state)).toEqual(['active', 'active']);
    expect(body.bons.map((b: any) => b.state).sort()).toEqual(['active', 'active', 'expired', 'used']);
    const offer = (id: string) => body.offers.find((o: any) => o.id === id), item = (id: string) => body.sections.flatMap((x: any) => x.items).find((x: any) => x.id === id);
    expect(offer('libre')).toMatchObject({ title: '−5% sur ta commande', state: 'available', bons: ['actif'], sticker: null });
    expect(offer('reglee')).toMatchObject({ state: 'held', bons: ['bientot'], againOn: null });
    expect(offer('epuisee')).toMatchObject({ state: 'sold_out' });
    expect(body.sections.map((x: any) => x.id)).toEqual(['serie', 'stickers']);
    expect([item('premium-solo').state, item('premium-doppio').state, item('premium-turbo').state, item('premium-chevaliere')]).toEqual(['owned', 'available', 'locked', expect.objectContaining({ state: 'missing', missing: 799 })]);
  });
  it('invité : le catalogue, à échanger une fois connecté', async () => {
    const { body } = await call('shop');
    expect(body.offers.map((o: any) => o.state).sort()).toEqual(['guest', 'guest', 'sold_out']);
    expect(body.sections[0].items[0]).toMatchObject({ id: 'premium-solo', price: 75, state: 'guest', missing: 0 });
  });
  it('reprise plus tard, et offre à prendre une seule fois', async () => {
    await db.update(s.redemptions).set({ usedAt: now });
    expect((await call('shop', ada)).body.offers.find((o: any) => o.id === 'reglee')).toMatchObject({ state: 'later', againOn: expect.stringMatching(/^\d{4}-\d\d-\d\d$/) });
    await db.update(s.offers).set({ once: true });
    expect((await call('shop', ada)).body.offers.find((o: any) => o.id === 'reglee').state).toBe('once_done');
  });
  it('bon d’un café : celui qui finit le premier ; jamais un bon expiré, utilisé, d’une autre adresse ou d’un autre membre', async () => {
    expect((await call('bons', ada)).body).toMatchObject({ signedIn: true, count: 2, bon: { id: 'bientot', state: 'active', url: '/fr/passport/portefeuille/#bon-bientot' } });
    expect((await call('bons', ada, '?cafeId=k2')).body).toEqual({ signedIn: true, count: 0, bon: null }); // celui de Zoé
    expect((await call('bons', vide)).body).toEqual({ signedIn: true, count: 0, bon: null });
    await db.update(s.redemptions).set({ usedAt: now });
    expect((await call('bons', ada)).body.bon).toBeNull();
    expect((await call('bons', ada, '')).res.status).toBe(400);
  });
});

describe('À visiter et journal d’un café', () => {
  it('à visiter d’abord, déjà visités ensuite', async () => {
    const { body } = await call('favorites', ada);
    expect(body.toVisit).toEqual([expect.objectContaining({ id: 'k5', address: 'Rue 5', cafeStatus: 'published', status: 'saved' })]);
    expect(body.visited).toEqual([expect.objectContaining({ id: 'k1', status: 'confirmed' })]);
    expect((await call('favorites', vide)).body).toEqual({ signedIn: true, toVisit: [], visited: [] });
  });
  it('journal : mes passages ici, note et photo comprises ; vide pour un café jamais visité ou inconnu', async () => {
    const { body } = await call('journal', ada);
    expect(body).toMatchObject({ total: 2, next: null, passages: [{ id: 'v1', status: 'confirmed', note: 'NOTE-ADA', photo: '/api/visits/v1/photo/' }, { id: 'v2', day: '2025-03', status: 'souvenir', note: null, photo: null }] });
    for (const q of ['?cafeId=k9', '?cafeId=inconnu']) expect((await call('journal', ada, q)).body).toEqual({ signedIn: true, total: 0, passages: [], next: null });
    expect((await call('journal', ada, '')).res.status).toBe(400);
  });
  it('plus de 30 passages : deux tranches sans trou ni doublon ; le curseur d’un autre membre ne montre jamais les siens', async () => {
    const many = (userId: string, n: number) => Array.from({ length: n }, (_, i) => ({ id: `${userId}-${i}`, userId, cafeId: 'k4', visitedOn: new Date(Date.UTC(2026, 0, 1 + i)).toISOString().slice(0, 10), confirmation: 'declared' as const, createdAt: now }));
    for (const v of [...many('ada', 35), ...many('zoe', 40)]) await db.insert(s.visits).values(v);
    const first = (await call('journal', ada, '?cafeId=k4')).body, second = (await call('journal', ada, `?cafeId=k4&apres=${first.next}`)).body;
    expect([first.total, first.passages.length, second.passages.length, second.next]).toEqual([35, 30, 5, null]);
    expect(new Set([...first.passages, ...second.passages].map((p: any) => p.id)).size).toBe(35);
    const zoes = (await call('journal', zoe, '?cafeId=k4')).body.next, got = (await call('journal', ada, `?cafeId=k4&apres=${zoes}`)).body;
    expect(got.passages.length).toBeGreaterThan(0);
    expect(got.passages.every((p: any) => p.id.startsWith('ada-'))).toBe(true);
    expect((await call('journal', ada, "?cafeId=k4&apres=1' OR 1=1")).body.passages).toHaveLength(30); // curseur illisible : la première tranche
  });
});

it('fiche publique : ni avis signalé ou retiré, ni nom d’un profil privé, ni habitué qui n’a pas choisi d’apparaître', async () => {
  const on = (id: string, n: number) => ({ id, userId: id.split('-')[0], cafeId: 'k1', visitedOn: `2026-11-0${n}`, confirmation: 'confirmed' as const, createdAt: now });
  await seedUser(db, 'max'); await seedUser(db, 'privelea');
  await db.insert(s.visits).values([on('zoe-1', 1), on('zoe-2', 2), on('vide-1', 1), on('max-1', 1), on('privelea-1', 1)]);
  const set = (id: string, v: object) => db.update(s.user).set(v).where(eq(s.user.id, id));
  await set('zoe', { handle: 'zoe-cachee' }); // la plus assidue, mais ni profil public ni classement
  await set('vide', { handle: 'vide-classe', rankingOptIn: true });
  await set('max', { handle: 'max-public', profilePublic: true });
  await db.insert(s.reviews).values((['published', 'hidden', 'removed', 'published'] as const).map((status, i) => ({ id: `av${i}`, userId: ['max', 'zoe', 'vide', 'privelea'][i], cafeId: 'k1', body: `AVIS-${i}`, tags: [`tag${i}`], status, createdAt: now, updatedAt: now })));
  const res = await detail({ ...apiCtx(new Request('https://wheres.coffee/api/cafes/liege/cafe-1.json'), ada, { city: 'liege', cafe: 'cafe-1' }), site: new URL('https://wheres.coffee') }) as Response;
  const { cafe } = await res.json() as any, text = JSON.stringify(cafe);
  expect(cafe.reviews.items.map((r: any) => [r.body, r.author, r.url]).sort()).toEqual([['AVIS-0', 'max-public', 'https://wheres.coffee/fr/membres/max-public/'], ['AVIS-3', 'Membre', null]]);
  expect(cafe.reviews.liked.map((t: any) => t.tag).sort()).toEqual(['tag0', 'tag3']);
  expect(cafe.regulars.rows.map((r: any) => [r.handle, r.url]).sort()).toEqual([['max-public', 'https://wheres.coffee/fr/membres/max-public/'], ['vide-classe', null]]);
  for (const x of ['zoe', 'AVIS-1', 'AVIS-2', 'privelea', '@example.com']) expect(text, x).not.toContain(x);
});
