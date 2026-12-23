import { beforeEach, describe, expect, it } from 'vitest';
import type { Db } from '../../src/db/client';
import { addVisit } from '../../src/domain/collection';
import { GET } from '../../src/pages/api/proximite.json';
import { nearbyHints } from '../../src/lib/sticker-collection';
import { apiCtx, seedUser, seedWorld } from '../helpers/fixtures';

let db: Db;
let u1: Awaited<ReturnType<typeof seedUser>>;
beforeEach(async () => { db = await seedWorld(6); u1 = await seedUser(db, 'u1'); });
const get = async (user?: typeof u1) => { const res = await GET(apiCtx(new Request('https://wheres.coffee/api/proximite.json'), user as any)); return { res, body: await res.json() as any }; };

describe('proximité : ce que le passeport dit de chaque café', () => {
  it('sans compte : rien, jamais en cache partagé', async () => {
    const { res, body } = await get();
    expect(body).toEqual({ cafes: {} });
    expect(res.headers.get('cache-control')).toBe('private, no-store');
  });
  it('déjà visité ou non, pour tous les cafés du guide', async () => {
    await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01', position: null });
    const { body } = await get(u1);
    expect(Object.keys(body.cafes)).toHaveLength(6);
    expect(body.cafes.k1).toEqual({ seen: true });
    expect(body.cafes.k2.seen).toBeUndefined();
  });
  it('sticker presque complété : quartier entamé, trois cafés au plus, sélection de référence seulement', () => {
    const cafe = (id: string) => ({ id, citySlug: 'liege', quartier: 'Outremeuse', tags: [] });
    const id = 'quartier:liege:outremeuse';
    const hint = (current: number, target: number, ref = ['b'], held: string[] = []) => nearbyHints([cafe('a'), cafe('b')], {
      history: [{ cafeId: 'a' }], heldIds: new Set(held), progress: { [id]: { current, target } },
      info: { [id]: { name: 'Outremeuse', description: '', family: 'quartier', city: 'Liège', citySlug: 'liege' } },
    }, new Set(ref)).b;
    expect(hint(2, 3)).toEqual({ goal: 'Outremeuse', left: 1 });
    expect(hint(0, 3)).toEqual({}); // pas entamé
    expect(hint(1, 5)).toEqual({}); // encore loin
    expect(hint(2, 3, [])).toEqual({}); // ne compterait pas
    expect(hint(2, 3, ['b'], [id])).toEqual({}); // déjà obtenu
  });
});
