import { beforeEach, describe, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import { addVisit } from '../../src/domain/collection';
import { evaluateBadges } from '../../src/domain/badges';
import { GET } from '../../src/pages/api/stickers.json';
import { pocketCollection } from '../../src/lib/sticker-collection';
import { badgeArtSrc, BADGE_STICKERS, DISTRICT_ART, PARTNER_STICKERS, PREMIUM_STICKERS, RULE_ART, stickerPng, STICKERS, stickerSrc } from '../../src/lib/stickers';
import { apiCtx, seedUser, seedWorld } from '../helpers/fixtures';

const PNG = Object.keys(import.meta.glob('/public/brand/stickers/png/**/*.png')).map((p) => p.replace('/public', ''));
let db: Db;
let u1: Awaited<ReturnType<typeof seedUser>>;
beforeEach(async () => { db = await seedWorld(12); u1 = await seedUser(db, 'u1'); });
const get = async (user?: typeof u1) => { const res = await GET(apiCtx(new Request('https://wheres.coffee/api/stickers.json'), user as any)); return { res, body: await res.json() as any }; };

describe('collection pour l’iPhone', () => {
  it('sans compte : vide, pour effacer celle du compte d’avant', async () => {
    const { res, body } = await get();
    expect(body).toEqual({ total: 0, stickers: [] });
    expect(res.headers.get('cache-control')).toBe('private, no-store');
  });
  it('mes stickers obtenus, avec une image PNG qui existe', async () => {
    await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01', position: null });
    await evaluateBadges(db, 'u1');
    const { body } = await get(u1);
    expect(body.total).toBeGreaterThan(0);
    expect(body.stickers.length).toBeGreaterThan(0);
    for (const s of body.stickers) { expect(s.name).toBeTruthy(); expect(PNG).toContain(s.art); }
  });
  it('le prochain sticker dit s’il se compte en cafés : le widget n’écrit « Plus qu’un café ! » que dans ce cas', () => {
    const next = (id: string, family: string) => pocketCollection({
      progress: { [id]: { current: 4, target: 5 } }, info: { [id]: { name: 'X', description: '', family } },
      heldIds: new Set(), publishedCities: new Set(), mine: [], shopMine: [],
    } as any, 0).next;
    expect(next('quartier:liege:outremeuse', 'quartier')).toEqual({ name: 'X', left: 1, cafe: true });
    expect(next('bronze:liege', 'ville')?.cafe).toBe(true);
    for (const [id, f] of [['carnet-complet:liege', 'ville'], ['coffee-traveller', 'voyage'], ['tour-liege', 'voyage'], ['one-more', 'avis']]) expect(next(id, f)?.cafe).toBe(false);
  });
  it('chaque dessin du registre a son PNG (node scripts/brand-png.mjs)', () => {
    const all = [...STICKERS.map(stickerSrc), ...PARTNER_STICKERS.map(stickerSrc), ...PREMIUM_STICKERS.map(stickerSrc), ...Object.values(DISTRICT_ART), ...Object.values(RULE_ART), ...Object.keys(BADGE_STICKERS).map((id) => badgeArtSrc(id)!)];
    expect(all.map(stickerPng).filter((p) => !PNG.includes(p))).toEqual([]);
  });
});
