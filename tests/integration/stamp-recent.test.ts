import { env } from 'cloudflare:workers';
import { beforeAll, describe, expect, it } from 'vitest';
import { addPastVisits, addVisit } from '../../src/domain/collection';
import { GET } from '../../src/pages/api/visits';
import { apiCtx, seedUser, seedWorld } from '../helpers/fixtures';

// Feuille « Où es-tu ? » : les dernières adresses du membre, pour retamponner sans chercher.
let user: Awaited<ReturnType<typeof seedUser>>;
const get = (as: unknown = user) => GET(apiCtx(new Request('https://wheres.coffee/api/visits/', { headers: { accept: 'application/json' } }), as));

beforeAll(async () => {
  const db = await seedWorld(5);
  for (const t of ['visits', 'woffee_ledger', 'user_badges', 'user']) await env.DB.prepare(`DELETE FROM "${t}"`).run();
  user = await seedUser(db, 'u1');
  await seedUser(db, 'u2');
  for (const [cafeId, visitedOn] of [['k1', '2026-12-01'], ['k2', '2026-12-10'], ['k1', '2026-12-15'], ['k3', '2026-12-05'], ['k4', '2026-11-20']]) await addVisit(db, 'u1', { cafeId, visitedOn });
  await addVisit(db, 'u2', { cafeId: 'k5', visitedOn: '2026-12-20' });
  await addPastVisits(db, 'u1', [{ cafeId: 'k5' }]); // souvenir sans date, saisi aujourd'hui : il ne passe pas devant les vrais passages
});

describe('GET /api/visits', () => {
  it('trois cafés distincts, du passage le plus récent au plus ancien, sans ceux des autres membres ni les souvenirs', async () => {
    const res = await get();
    expect(res.status).toBe(200);
    expect(res.headers.get('cache-control')).toBe('private, no-store');
    expect(await res.json()).toEqual({ cafes: ['k1', 'k2', 'k3'] });
  });

  it('sans compte : refusé', async () => {
    const res = await Promise.resolve().then(() => get(null)).catch((e: { response: Response }) => e.response);
    expect(res.status).toBe(401);
  });
});
