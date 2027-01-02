import { env } from 'cloudflare:workers';
import { eq } from 'drizzle-orm';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { evaluateBadges, FIRST_STAMP_WOFFEES } from '../../src/domain/badges';
import { acceptFriend, blockRequester, dropFriend, requestFriend } from '../../src/domain/friends';
import { loadPassport } from '../../src/domain/passport';
import { GET as detail } from '../../src/pages/api/cafes/[city]/[cafe].json';
import { GET as bons } from '../../src/pages/api/me/bons';
import { GET as bon } from '../../src/pages/api/me/bons/[id]';
import { GET as amis } from '../../src/pages/api/me/friends';
import { GET as contributions } from '../../src/pages/api/me/contributions';
import { GET as couronnes } from '../../src/pages/api/me/crowns';
import { GET as favorites } from '../../src/pages/api/me/favorites';
import { GET as moi } from '../../src/pages/api/me/index';
import { GET as journal } from '../../src/pages/api/me/journal';
import { GET as month } from '../../src/pages/api/me/month';
import { GET as passport } from '../../src/pages/api/me/passport';
import { GET as secretPng } from '../../src/pages/api/me/secrets/[id].png';
import { GET as document } from '../../src/pages/api/me/document';
import { GET as settings } from '../../src/pages/api/me/settings';
import { GET as shop } from '../../src/pages/api/me/shop';
import { POST as claim } from '../../src/pages/api/me/stickers';
import { GET as woffees } from '../../src/pages/api/me/woffees';
import { GET as year } from '../../src/pages/api/me/year';
import { SCC, SECRET_STICKERS } from '../../src/secret/scc/catalog';
import { secretExplanation, secretLabel } from '../../src/secret/scc/i18n';
import { apiCtx, seedUser, seedWorld } from '../helpers/fixtures';

const DAY = 864e5, now = new Date(), soon = new Date(+now + 3 * DAY), later = new Date(+now + 20 * DAY), past = new Date(+now - DAY);
const day = (n: number) => new Date(+now - n * DAY).toISOString().slice(0, 10);
const ROUTES = { moi: [moi, ''], passport: [passport, ''], shop: [shop, ''], bons: [bons, '?cafeId=k1'], favorites: [favorites, ''], journal: [journal, '?cafeId=k1'], toutJournal: [journal, ''], annee: [year, ''], mois: [month, ''], releve: [woffees, ''], amis: [amis, ''], contributions: [contributions, ''], reglages: [settings, ''], document: [document, ''], couronnes: [couronnes, ''] } as const;
type User = Awaited<ReturnType<typeof seedUser>>;
let db: Db, ada: User, zoe: User, vide: User;
const call = async (name: keyof typeof ROUTES, user?: User, query: string = ROUTES[name][1], jar: Record<string, string> = {}) => {
  const res = await (ROUTES[name][0] as (c: unknown) => Promise<Response>)({ ...apiCtx(new Request(`https://wheres.coffee/api/me/${query}`), user), cookies: { get: (k: string) => (jar[k] ? { value: jar[k] } : undefined) } });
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
    for (const x of ['AAAA-1111', 'BBBB-2222', 'CCCC-3333', 'DDDD-4444', 'EEEE-5555', 'COMPTOIR5', 'cle-privee', 'NOTE-ZOE', 'dezoe', 'v4', '888777', 'zoe', 'zoe@example.com']) expect(text, x).not.toContain(x);
    expect(text.includes('ada@example.com')).toBe(name === 'reglages');
    expect(text.includes('NOTE-ADA')).toBe(name === 'journal' || name === 'toutJournal');
  });

  it.each(names)('%s : un sticker secret pas obtenu ne dit ni nom, ni règle, ni dessin', async (name) => {
    for (const u of [ada, vide, undefined]) { const text = JSON.stringify((await call(name, u)).body); for (const x of SECRETS) expect(text, x).not.toContain(JSON.stringify(x).slice(1, -1)); }
  });

  it('nombre de requêtes en base, par route (invité, membre)', async () => {
    const spy = vi.spyOn(env.DB, 'prepare'), n: Record<string, [number, number]> = {};
    for (const name of names) { spy.mockClear(); await call(name); const guest = spy.mock.calls.length; spy.mockClear(); await call(name, ada); n[name] = [guest, spy.mock.calls.length]; }
    spy.mockRestore();
    expect(n).toEqual({ moi: [0, 16], passport: [0, 17], shop: [1, 4], bons: [0, 1], favorites: [0, 2], journal: [0, 3], toutJournal: [0, 3], annee: [0, 3], mois: [0, 1], releve: [0, 10], amis: [0, 5], contributions: [0, 1], reglages: [0, 2], document: [0, 12], couronnes: [0, 3] });
  });
});

describe('Moi', () => {
  it('membre : nom, solde, droits, compteurs', async () => {
    await db.insert(s.businessManagers).values({ userId: 'ada', cafeId: 'k3', grantedAt: now } as never);
    expect((await call('moi', ada)).body).toMatchObject({ signedIn: true, name: 'ada', initial: 'A', headerInitial: 'A', image: null, woffees: 200, profileUrl: null, manager: true, admin: false, counts: { passages: 3, cafes: 2, toVisit: 1, friendRequests: 0, gestion: 0 } });
    expect((await call('moi', { ...zoe, role: 'admin' })).body).toMatchObject({ admin: true, manager: false });
  });
  it('sans nom public, l’en-tête montre la casquette, comme sur le site', async () => {
    expect((await call('moi', { ...vide, name: '', publicName: null } as never)).body).toMatchObject({ headerInitial: null, initial: expect.stringMatching(/./) });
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
    expect(got).toEqual([expect.objectContaining({ id: SCC.zigzag, art: `/api/me/secrets/${SCC.zigzag}.png`, seen: false })]);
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
  it('un bon : son code pour son membre seulement, et tant qu’il est à utiliser', async () => {
    const read = async (id: string, user?: User) => {
      const res = await (bon as (c: unknown) => Promise<Response>)({ ...apiCtx(new Request(`https://wheres.coffee/api/me/bons/${id}/`), user), params: { id } });
      expect([res.status, res.headers.get('cache-control')]).toEqual([200, 'private, no-store']);
      return await res.json() as any;
    };
    expect(await read('bientot', ada)).toMatchObject({ signedIn: true, bon: { id: 'bientot', state: 'active', counter: false, code: 'BBBB-2222', title: 'Un filtre offert' } });
    expect((await read('actif', ada)).bon).toMatchObject({ counter: true, code: 'COMPTOIR5' }); // le code à encoder à la caisse, comme sur la page
    for (const [id, state] of [['expire', 'expired'], ['utilise', 'used']]) expect((await read(id, ada)).bon).toMatchObject({ state, code: null });
    for (const id of ['dezoe', 'inconnu', '']) expect(await read(id, ada)).toEqual({ signedIn: true, bon: null });
    expect(await read('bientot', zoe)).toEqual({ signedIn: true, bon: null });
    expect(await read('bientot')).toEqual({ signedIn: false });
  });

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

describe('mes couronnes', () => {
  it('un profil privé qui participe au classement lit les siennes ; ni public ni classé : aucune, et l’app sait pourquoi', async () => {
    expect((await call('couronnes', ada)).body).toEqual({ signedIn: true, listed: false, hasHandle: false, crowns: [] });
    await db.update(s.user).set({ handle: 'ada', profilePublic: false, rankingOptIn: false }).where(eq(s.user.id, 'ada'));
    expect((await call('couronnes', ada)).body).toEqual({ signedIn: true, listed: false, hasHandle: true, crowns: [] });
    await db.update(s.user).set({ rankingOptIn: true }).where(eq(s.user.id, 'ada'));
    const { res, body } = await call('couronnes', ada);
    expect(body).toEqual({ signedIn: true, listed: true, hasHandle: true, crowns: [{ name: expect.any(String), address: 'Rue 1', cityName: 'Liège', url: expect.stringMatching(/^\/fr\/belgique\/liege\/[^/]+\/$/), art: null }] });
    expect(res.headers.get('cache-control')).toBe('private, no-store');
    expect((await call('couronnes', zoe)).body.crowns).toEqual([]);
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
    for (const q of ['?cafeId=k9', '?cafeId=inconnu']) expect((await call('journal', ada, q)).body).toEqual({ signedIn: true, total: 0, passages: [], next: null, friendsHere: null });
  });
  it('journal d’un café : « zoe-h a un tampon ici. », la phrase du site ; jamais une visite notée, un ami qui cache ses passages, ni hors de la première tranche d’un café', async () => {
    const here = async (u: User, q = '?cafeId=k1') => (await call('journal', u, q)).body.friendsHere;
    await db.update(s.user).set({ handle: 'zoe-h' }).where(eq(s.user.id, 'zoe'));
    await db.insert(s.friendships).values({ id: 'f1', fromId: 'ada', toId: 'zoe', toHandle: 'zoe-h', createdAt: now, acceptedAt: now } as never);
    expect(await here(ada)).toBeNull(); // v4 est une visite notée
    await db.update(s.visits).set({ confirmation: 'confirmed', confirmedAt: now }).where(eq(s.visits.id, 'v4'));
    expect(await here(ada)).toBe('zoe-h a un tampon ici.');
    expect([await here(ada, '?cafeId=k2'), await here(vide)]).toEqual([null, null]); // ailleurs, ou sans ami
    expect(JSON.stringify((await call('journal', ada)).body)).not.toContain('NOTE-ZOE');
    for (const q of ['', '?cafeId=k1&apres=']) expect((await call('journal', ada, q)).body.friendsHere, q).toBe(q ? 'zoe-h a un tampon ici.' : undefined);
    expect((await call('journal')).body).toEqual({ signedIn: false });
    for (const hider of ['zoe', 'ada']) {
      await db.update(s.user).set({ friendsHideVisits: true }).where(eq(s.user.id, hider));
      expect(await here(ada), hider).toBeNull();
      await db.update(s.user).set({ friendsHideVisits: false }).where(eq(s.user.id, hider));
    }
    await db.update(s.friendships).set({ acceptedAt: null }).where(eq(s.friendships.id, 'f1'));
    expect(await here(ada)).toBeNull(); // une demande en attente ne montre rien
  });
  it('plus de 30 passages : deux tranches sans trou ni doublon ; le curseur d’un autre membre ne montre jamais les siens', async () => {
    const many = (userId: string, n: number) => Array.from({ length: n }, (_, i) => ({ id: `${userId}-${i}`, userId, cafeId: 'k4', visitedOn: new Date(Date.UTC(2026, 0, 1 + i)).toISOString().slice(0, 10), confirmation: 'declared' as const, createdAt: now }));
    for (const v of [...many('ada', 35), ...many('zoe', 40)]) await db.insert(s.visits).values(v);
    const first = (await call('journal', ada, '?cafeId=k4')).body, second = (await call('journal', ada, `?cafeId=k4&apres=${first.next}`)).body;
    expect(['friendsHere' in first, 'friendsHere' in second]).toEqual([true, false]); // la phrase ne voyage qu'avec la première tranche
    expect([first.total, first.passages.length, second.passages.length, second.next]).toEqual([35, 30, 5, null]);
    expect(new Set([...first.passages, ...second.passages].map((p: any) => p.id)).size).toBe(35);
    const zoes = (await call('journal', zoe, '?cafeId=k4')).body.next, got = (await call('journal', ada, `?cafeId=k4&apres=${zoes}`)).body;
    expect(got.passages.length).toBeGreaterThan(0);
    expect(got.passages.every((p: any) => p.id.startsWith('ada-'))).toBe(true);
    expect((await call('journal', ada, '?cafeId=k4&apres=')).body.passages).toHaveLength(30); // vide : la première tranche
    for (const bad of ["1' OR 1=1", 'abc', first.next.slice(0, 12)]) {
      const { res, body } = await call('journal', ada, `?cafeId=k4&apres=${encodeURIComponent(bad)}`);
      expect([res.status, res.headers.get('cache-control'), body], bad).toEqual([400, 'private, no-store', { error: 'apres invalide' }]);
    }
  });
});

describe('journal complet, année, mois', () => {
  it('journal : tout, puis filtré par statut, ville, année ; « Mes cafés » et les choix de filtres dans la première tranche', async () => {
    const { body } = await call('toutJournal', ada);
    expect(body.passages.map((p: any) => [p.id, p.cafe.id])).toEqual([['v1', 'k1'], ['v2', 'k1'], ['v3', 'k2']]); // sans date : en dernier
    expect(body.filters).toEqual({ cities: [{ id: 'lg', name: 'Liège' }], years: [day(2).slice(0, 4), '2025'], statuses: ['confirmed', 'declared', 'souvenir'] });
    expect(body.cafes).toEqual(expect.arrayContaining([expect.objectContaining({ id: 'k1', passages: 2, lastDay: day(2), status: 'confirmed' }), expect.objectContaining({ id: 'k2', passages: 1, lastDay: null, status: 'souvenir' })]));
    const ids = async (q: string) => { const b = (await call('toutJournal', ada, q)).body; expect(b.total).toBe(b.passages.length); return b.passages.map((p: any) => p.id); };
    expect(await ids('?statut=souvenir')).toEqual(['v2', 'v3']);
    expect(await ids('?statut=confirmed&ville=lg')).toEqual(['v1']);
    expect(await ids('?annee=2025')).toEqual(['v2']);
    expect(await ids('?ville=nulle-part')).toEqual([]);
    expect((await call('toutJournal', vide)).body).toMatchObject({ total: 0, passages: [], cafes: [], next: null });
  });
  it('« Mes cafés » : un souvenir daté au mois donne le mois, jamais un jour inventé ; un jour connu du même mois passe devant', async () => {
    const v = { userId: 'vide', confirmation: 'declared' as const, createdAt: now };
    await db.insert(s.visits).values([{ ...v, id: 'm1', cafeId: 'k1', visitedOn: '2025-03-01', retro: 'month' }, { ...v, id: 'm2', cafeId: 'k2', visitedOn: '2025-03-01', retro: 'month' }, { ...v, id: 'm3', cafeId: 'k2', visitedOn: '2025-03-02' }, { ...v, id: 'm4', cafeId: 'k3', visitedOn: '2025-04-01', retro: 'month' }, { ...v, id: 'm5', cafeId: 'k3', visitedOn: '2025-03-31' }]);
    const { cafes, filters } = (await call('toutJournal', vide)).body;
    expect(Object.fromEntries(cafes.map((c: any) => [c.id, c.lastDay]))).toEqual({ k1: '2025-03', k2: '2025-03-02', k3: '2025-04' });
    expect(cafes.toSorted((a: any, b: any) => b.lastDay.localeCompare(a.lastDay)).map((c: any) => c.id)).toEqual(['k3', 'k2', 'k1']); // l'ordre de la page
    expect(filters.years).toEqual(['2025']);
  });
  it('année : un écran par donnée présente, un secret compté sans être nommé ; vide sans passage', async () => {
    await db.insert(s.secretStickers).values({ userId: 'ada', stickerId: SCC.zigzag, awardedAt: now });
    await db.update(s.visits).set({ visitedOn: day(0) }).where(eq(s.visits.id, 'v1')); // dans l'année en cours, quel que soit le jour du test
    const { body } = await call('annee', ada), text = JSON.stringify(body);
    expect(body.screens.find((x: any) => x.id === 'stickers')).toMatchObject({ value: 1, note: 'Dont 1 sticker secret.' });
    expect(body.shareText).toContain('en cafés');
    for (const x of SECRETS) expect(text).not.toContain(JSON.stringify(x).slice(1, -1));
    expect((await call('annee', vide)).body).toMatchObject({ passages: 0, screens: [], stickers: [] });
  });
  it('mois : celui demandé, jamais dans le futur ; coupé sur cet appareil, rien n’est lu', async () => {
    expect((await call('mois', ada, '?m=2025-03')).body).toMatchObject({ off: false, month: '2025-03', label: 'mars 2025', current: false, previous: null, passages: 1, figures: [{ value: 1, unit: 'passage' }, { value: 1, unit: 'café différent' }, { value: 1, unit: 'nouveau café' }], lines: [] });
    expect((await call('mois', ada, '?m=2999-01')).body.current).toBe(true);
    expect((await call('mois', ada, '', { wc_manies: 'ada|off' })).body).toEqual({ signedIn: true, off: true });
    expect((await call('mois', ada, '', { wc_manies: 'zoe|off' })).body.off).toBe(false); // le réglage d'un autre compte
  });
});

describe('stickers en attente', () => {
  const post = async (user?: User) => (claim as (c: unknown) => Promise<Response>)(apiCtx(new Request('https://wheres.coffee/api/me/stickers/', { method: 'POST' }), user));
  const state = async () => ({ badges: (await db.select().from(s.userBadges)).map((b) => [b.userId, b.badgeId]).sort(), ledger: (await db.select().from(s.woffeeLedger)).map((l) => [l.userId, l.reason, l.ref, l.amount]).sort() });
  it('attribue exactement ce que le passeport du site attribue, une seule fois, même demandé deux fois ensemble', async () => {
    await evaluateBadges(db, 'ada');
    const wanted = await state();
    await db.delete(s.userBadges); await db.delete(s.woffeeLedger).where(eq(s.woffeeLedger.reason, 'badge'));
    const answers = await Promise.all((await Promise.all([post(ada), post(ada)])).map((r) => r.json() as any));
    expect(await state()).toEqual(wanted);
    const told = answers.flatMap((a) => a.stickers.map((x: any) => x.id));
    expect(told.sort()).toEqual(wanted.badges.map(([, id]) => id).sort()); // chacun annoncé une fois
    expect((await call('passport', ada)).body.pending).toBe(false);
    const again = await (await post(ada)).json() as any;
    expect(again).toMatchObject({ signedIn: true, stickers: [] });
    expect(await state()).toEqual(wanted);
  });
  it('secrets : les mêmes qu’à l’ouverture du passeport du site, prêts à être révélés', async () => {
    for (let i = 1; i <= 12; i++) await db.insert(s.visits).values({ id: `p${i}`, userId: 'vide', cafeId: `k${i}`, visitedOn: day(3), confirmation: 'declared', createdAt: now });
    const secrets = async () => (await db.select().from(s.secretStickers)).map((x) => `${x.userId} ${x.stickerId}`).sort();
    await loadPassport(db, 'vide', { award: true });
    const wanted = { ...await state(), secrets: await secrets() };
    expect(wanted.secrets).toEqual([`vide ${SCC.jackpot}`]);
    for (const t of [s.userBadges, s.secretStickers]) await db.delete(t);
    await db.delete(s.woffeeLedger).where(eq(s.woffeeLedger.reason, 'badge'));
    expect((await post(vide)).status).toBe(200);
    expect({ ...await state(), secrets: await secrets() }).toEqual(wanted);
    expect((await call('passport', vide)).body.stickers).toContainEqual(expect.objectContaining({ id: SCC.jackpot, family: 'secret', seen: false }));
  });
  it('trop d’appels : 429 avec un délai, rien d’attribué ; les autres membres passent', async () => {
    const max = await seedUser(db, 'max');
    for (let i = 0; i < 20; i++) expect((await post(max)).status).toBe(200);
    await db.insert(s.visits).values({ id: 'trop', userId: 'max', cafeId: 'k1', visitedOn: day(1), confirmation: 'confirmed', confirmedAt: now, createdAt: now });
    const before = await state(), res = await post(max);
    expect([res.status, res.headers.get('retry-after')]).toEqual([429, '60']);
    expect(await state()).toEqual(before);
    expect((await call('passport', max)).body.pending).toBe(true);
    expect((await post(zoe)).status).toBe(200);
  });
  it('sans session : 401, rien d’écrit', async () => {
    const before = await state();
    try { await post(); expect.unreachable(); } catch (e) { expect((e as { response: Response }).response.status).toBe(401); }
    expect(await state()).toEqual(before);
  });
});

it('image d’un sticker secret : pour qui l’a, et la même 404 pour tous les autres cas', async () => {
  await db.insert(s.secretStickers).values({ userId: 'ada', stickerId: SCC.zigzag, awardedAt: now });
  const get = async (id: string, user?: User) => { const r = await (secretPng as (c: unknown) => Promise<Response>)(apiCtx(new Request('https://wheres.coffee/x'), user, { id })); return { r, bytes: new Uint8Array(await r.arrayBuffer()) }; };
  const ok = await get(SCC.zigzag, ada);
  expect([ok.r.status, ok.r.headers.get('content-type'), ok.r.headers.get('cache-control'), [...ok.bytes.slice(1, 4)]]).toEqual([200, 'image/png', 'private, max-age=86400', [80, 78, 71]]);
  const no = await Promise.all([get(SCC.zigzag, zoe), get(SCC.zigzag), get(SCC.jackpot, ada), get('inconnu', ada), get('../catalog', ada)]);
  for (const x of no) expect([x.r.status, new TextDecoder().decode(x.bytes), x.r.headers.get('cache-control')]).toEqual([404, 'Introuvable', 'private, no-store']);
  // Chaque secret a son image, et aucune n'est dans public/.
  await db.insert(s.secretStickers).values(Object.values(SCC).map((stickerId) => ({ userId: 'vide', stickerId, awardedAt: now })));
  for (const id of Object.values(SCC)) expect((await get(id, vide)).r.status, id).toBe(200);
  expect(Object.keys(import.meta.glob('/public/**/scc_*'))).toEqual([]);
});

describe('relevé, amis, contributions, réglages', () => {
  it('relevé : du plus récent au plus ancien, solde courant ; règles dans la Boutique, aussi pour un invité', async () => {
    await db.insert(s.woffeeLedger).values({ id: 'l3', userId: 'ada', amount: -75, reason: 'sticker', ref: 'sticker:premium-solo', createdAt: new Date(+now + 1000) });
    expect((await call('releve', ada)).body).toMatchObject({ woffees: 125, entries: [{ label: 'Sticker Solo', amount: -75, balance: 125 }, { amount: 200, balance: 200 }] });
    expect((await call('shop')).body.rules[0]).toEqual({ woffees: 30, label: 'Première visite confirmée sur place d’un café' });
    // Le gain du premier tampon, dit à l'invité comme au membre : le montant de la règle, dans la phrase du site.
    const line = `Ton premier tampon confirmé sur place rapporte ${FIRST_STAMP_WOFFEES}\u00A0woffees, les points de la maison.`;
    for (const who of [undefined, ada]) expect((await call('shop', who)).body.firstStamp).toEqual({ woffees: FIRST_STAMP_WOFFEES, line });
  });
  it('amis : un ami qui cache ses passages n’a ni nombre ni café ; un inconnu ne voit rien', async () => {
    await db.update(s.user).set({ handle: 'zoe-h', friendsHideVisits: true }).where(eq(s.user.id, 'zoe'));
    await db.update(s.visits).set({ confirmation: 'confirmed', confirmedAt: now }).where(eq(s.visits.id, 'v4'));
    await db.insert(s.friendships).values({ id: 'f1', fromId: 'ada', toId: 'zoe', toHandle: 'zoe-h', createdAt: now, acceptedAt: now } as never);
    expect((await call('amis', ada)).body.friends).toEqual([{ id: 'f1', name: 'zoe-h', url: null, cafes: null, last: [] }]);
    await db.update(s.user).set({ friendsHideVisits: false }).where(eq(s.user.id, 'zoe'));
    expect((await call('amis', ada)).body.friends).toEqual([{ id: 'f1', name: 'zoe-h', url: null, cafes: 1, last: [{ name: 'Café 1', url: '/fr/belgique/liege/cafe-1/', week: expect.any(String) }] }]);
    expect((await call('amis', vide)).body).toMatchObject({ incoming: [], outgoing: [], friends: [], board: [] });
  });
  describe('amis : ce que la page tait', () => {
    beforeEach(async () => { for (const id of ['ada', 'zoe', 'vide']) await db.update(s.user).set({ handle: `${id}-h` }).where(eq(s.user.id, id)); });
    const demand = async (from: string, to: string) => (await requestFriend(db, from, `${to}-h`)).id;
    it('je cache mes passages : je ne vois plus ceux de mes amis, ni le classement', async () => {
      await db.update(s.visits).set({ confirmation: 'confirmed', confirmedAt: now }).where(eq(s.visits.id, 'v4'));
      const id = await demand('ada', 'zoe');
      await acceptFriend(db, 'zoe', id);
      expect((await call('amis', ada)).body).toMatchObject({ hidesVisits: false, friends: [{ cafes: 1 }] });
      await db.update(s.user).set({ friendsHideVisits: true }).where(eq(s.user.id, 'ada'));
      expect((await call('amis', ada)).body).toMatchObject({ hidesVisits: true, friends: [{ id, name: 'zoe-h', cafes: null, last: [] }], board: [] });
      expect((await call('amis', zoe)).body.friends).toEqual([{ id, name: 'ada-h', url: null, cafes: null, last: [] }]);
    });
    it('demande refusée ou d’un membre bloqué : absente chez moi, toujours « envoyée » chez l’autre', async () => {
      const refused = await demand('zoe', 'ada'), blocked = await demand('vide', 'ada');
      expect((await call('amis', ada)).body.incoming).toHaveLength(2);
      await dropFriend(db, 'ada', refused);
      await blockRequester(db, 'ada', blocked);
      expect((await call('amis', ada)).body).toMatchObject({ incoming: [], outgoing: [], friends: [] });
      expect((await call('moi', ada)).body.counts.friendRequests).toBe(0);
      expect((await call('amis', zoe)).body.outgoing).toEqual([{ id: refused, name: 'ada-h' }]);
      expect((await call('amis', vide)).body.outgoing).toEqual([{ id: blocked, name: 'ada-h' }]);
    });
    it('demande à un pseudo inexistant : la même forme qu’à un pseudo qui existe', async () => {
      const real = await demand('ada', 'zoe'), ghost = await demand('ada', 'personne');
      const { outgoing } = (await call('amis', ada)).body;
      expect(outgoing.toSorted((a: any, b: any) => a.name.localeCompare(b.name))).toEqual([{ id: ghost, name: 'personne-h' }, { id: real, name: 'zoe-h' }]);
    });
    it('ancien ami : plus rien, ni chez l’un ni chez l’autre', async () => {
      await db.update(s.visits).set({ confirmation: 'confirmed', confirmedAt: now }).where(eq(s.visits.id, 'v4'));
      const id = await demand('ada', 'zoe');
      await acceptFriend(db, 'zoe', id);
      await dropFriend(db, 'zoe', id);
      for (const u of [ada, zoe]) expect((await call('amis', u)).body).toMatchObject({ incoming: [], outgoing: [], friends: [], board: [] });
    });
  });
  it('contributions : refus avec le mot de la rédaction ; pas de lien vers une fiche en brouillon', async () => {
    const c = { userId: 'ada', payload: { kind: 'hours' } as never, createdAt: now, updatedAt: now };
    await db.update(s.cafes).set({ status: 'draft' }).where(eq(s.cafes.id, 'k9'));
    await db.insert(s.contributions).values([{ ...c, id: 'r1', kind: 'hours', cafeId: 'k1', clientKey: 'r1', status: 'refused', memberReason: 'MOT-REDACTION' }, { ...c, id: 'r2', kind: 'hours', cafeId: 'k9', clientKey: 'r2', status: 'pending' }] as never);
    const rows = (await call('contributions', ada)).body.contributions, by = (id: string) => rows.find((x: any) => x.id === id);
    await db.update(s.cafes).set({ status: 'published' }).where(eq(s.cafes.id, 'k9')); // la base est commune au fichier
    expect(by('r1')).toMatchObject({ url: '/fr/belgique/liege/cafe-1/', status: 'refused', canWithdraw: false, message: { body: expect.stringContaining('MOT-REDACTION') } });
    expect(by('r2')).toMatchObject({ name: 'Café 9', url: null, message: null, canWithdraw: true });
  });
  it('réglages : un membre bloqué à profil privé reste « Membre », un profil public garde son pseudo', async () => {
    await db.update(s.user).set({ handle: 'zoe-cachee' }).where(eq(s.user.id, 'zoe'));
    await db.update(s.user).set({ handle: 'vide-public', profilePublic: true }).where(eq(s.user.id, 'vide'));
    await db.insert(s.userBlocks).values(['zoe', 'vide'].map((blockedId) => ({ blockerId: 'ada', blockedId, createdAt: now })));
    const { body } = await call('reglages', ada);
    expect(Object.fromEntries(body.blocked.map((b: any) => [b.id, b.name]))).toEqual({ zoe: 'Membre', vide: 'vide-public' });
    expect(JSON.stringify(body)).not.toContain('zoe-cachee');
  });
  it('contributions : les miennes, avec le mot de la rédaction ; jamais celles d’un autre', async () => {
    const c = { kind: 'new_place' as const, payload: { kind: 'new_place', name: 'Chez Test', city: 'Liège' } as never, createdAt: now, updatedAt: now };
    await db.insert(s.contributions).values([{ ...c, id: 'c1', userId: 'ada', clientKey: 'a', status: 'pending' }, { ...c, id: 'c2', userId: 'zoe', clientKey: 'b', status: 'pending' }] as never);
    expect((await call('contributions', ada)).body.contributions).toEqual([expect.objectContaining({ id: 'c1', name: 'Chez Test', url: null, status: 'pending', message: null, canWithdraw: true })]);
  });
  it('réglages : ceux du compte et ceux de cet appareil', async () => {
    expect((await call('reglages', ada, '', { wc_pres: 'ada|off', wc_manies: 'zoe|off' })).body).toMatchObject({ email: 'ada@example.com', handle: null, profilePublic: false, blocked: [], device: { dhab: true, dhabSince: null, manies: true, pres: false } });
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
