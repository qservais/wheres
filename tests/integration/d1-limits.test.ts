// D1 refuse plus de 100 paramètres liés par requête : aucune lecture ne doit casser quand le guide dépasse 100 cafés.
import { env } from 'cloudflare:workers';
import { beforeAll, describe, expect, it } from 'vitest';
import { eq } from 'drizzle-orm';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { evaluateBadges } from '../../src/domain/badges';
import { groupsOf } from '../../src/domain/cafe-groups';
import { listPublishedCafes } from '../../src/domain/cafes';
import { cityProgress } from '../../src/domain/collection';
import { loadSources } from '../../src/lib/linking';
import { GET as likes } from '../../src/pages/api/likes';
import { apiCtx, NOW, seedUser, seedWorld } from '../helpers/fixtures';

const N = 120;
let db: Db;
const ids = Array.from({ length: N }, (_, i) => `k${i + 1}`);

beforeAll(async () => {
  db = await seedWorld(N);
  await seedUser(db, 'max');
  // Le dernier café (hors du premier paquet) porte une photo, un groupe, une source, un like et une visite.
  await db.insert(s.cafeMedia).values({ id: 'm', cafeId: `k${N}`, r2Key: `cafes/k${N}/1.webp`, sourceUrl: 'https://x.test', author: 'X', platform: 'site officiel', retrievedAt: NOW, position: 1 });
  await db.insert(s.cafeGroups).values({ id: 'g', slug: 'g', name: 'G', cityId: 'lg', createdAt: NOW });
  await db.insert(s.cafeGroupMembers).values({ groupId: 'g', cafeId: `k${N}` });
  await db.insert(s.fieldSources).values({ cafeId: `k${N}`, field: 'horaires', sourceUrl: 'https://x.test/h', sourceType: 'site officiel', verifiedAt: NOW });
  await db.insert(s.cafeLikes).values({ cafeId: 'k99', voter: 'u:max', createdAt: NOW });
  await db.insert(s.visits).values([1, N].map((i) => ({ id: `v${i}`, userId: 'max', cafeId: `k${i}`, visitedOn: '2026-12-05', createdAt: NOW })));
}, 60_000);

describe(`${N} cafés publiés dans une ville`, () => {
  it('liste, photos, groupes et sources', async () => {
    const list = await listPublishedCafes(db);
    expect(list).toHaveLength(N);
    expect(list.find((c) => c.id === `k${N}`)!.photo?.key).toBe(`cafes/k${N}/1.webp`);
    expect((await groupsOf(db, ids)).get(`k${N}`)?.name).toBe('G');
    expect((await loadSources(db, ids)).get(`k${N}`)).toEqual([{ url: 'https://x.test/h', type: 'site officiel' }]);
  });

  it('progression du passeport sur la sélection de la ville', async () => {
    expect(await cityProgress(db, 'max', 'liege')).toEqual({ visited: 2, total: N });
    const { progress } = await evaluateBadges(db, 'max', NOW, { award: false });
    expect(progress['local-legend:liege']).toEqual({ current: 0, target: N });
    expect(progress['bronze:liege']).toEqual({ current: 2, target: 5 });
  });

  it('plus de 25 stickers gagnés d’un coup : tous attribués', async () => {
    await seedUser(db, 'tout');
    await env.DB.exec("UPDATE cafes SET quartier = 'Q' || (rowid % 40)"); // 40 quartiers de 3 cafés
    await env.DB.exec(`INSERT INTO visits (id, user_id, cafe_id, visited_on, confirmation, created_at) SELECT 't' || id, 'tout', id, '2026-12-05', 'declared', ${+NOW} FROM cafes`);
    const { newly } = await evaluateBadges(db, 'tout', NOW);
    expect(newly.length).toBeGreaterThan(40);
    expect(await db.$count(s.userBadges, eq(s.userBadges.userId, 'tout'))).toBe(newly.length);
  });

  it('« j’aime » : la liste demandée et le votant tiennent dans une requête', async () => {
    const res = await likes(apiCtx(new Request(`https://x.test/api/likes/?ids=${ids.join(',')}`), { id: 'max' }));
    const { counts, liked } = await res.json<{ counts: Record<string, number>; liked: string[] }>();
    expect(Object.keys(counts)).toHaveLength(99);
    expect(counts.k99).toBe(1);
    expect(liked).toEqual(['k99']);
  });
});
