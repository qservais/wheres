import { env } from 'cloudflare:workers';
import { beforeAll, describe, expect, it } from 'vitest';
import { POST } from '../../src/pages/api/nearby';
import { apiCtx, LIEGE, seedUser, seedWorld } from '../helpers/fixtures';

// « Je suis sur place » : k1, k2, k3… sont alignés tous les 0,001° de latitude (≈ 111 m) au nord de LIEGE.
let user: Awaited<ReturnType<typeof seedUser>>;
const at = (dLat: number, accuracy = 20) => ({ lat: LIEGE.lat + dLat, lon: LIEGE.lon, accuracy });
const post = (body: unknown, as: unknown = user) =>
  POST(apiCtx(new Request('https://wheres.coffee/api/nearby/', { method: 'POST', body: typeof body === 'string' ? body : JSON.stringify(body) }), as));
const rows = async () => {
  const { results } = await env.DB.prepare("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE '\\_cf%' ESCAPE '\\'").all<{ name: string }>();
  return Promise.all(results.map(async ({ name }) => [name, (await env.DB.prepare(`SELECT count(*) AS n FROM "${name}"`).first<{ n: number }>())!.n]));
};

beforeAll(async () => { user = await seedUser(await seedWorld(4), 'u1'); });

describe('POST /api/nearby', () => {
  it('un café à portée : lui seul, avec le chemin de sa fiche', async () => {
    const res = await post(at(0.0004));
    expect(res.status).toBe(200);
    expect(res.headers.get('cache-control')).toBe('private, no-store');
    expect(await res.json()).toEqual({ here: [{ name: 'Café 1', path: '/fr/belgique/liege/cafe-1/', meters: 67 }], nearest: null, vague: false });
  });

  it('plusieurs à portée : du plus proche au plus loin', async () => {
    const { here, nearest } = (await (await post(at(0.0013))).json()) as any;
    expect(here.map((c: any) => [c.name, c.meters])).toEqual([['Café 1', 33], ['Café 2', 78]]);
    expect(nearest).toBeNull();
  });

  it('aucun à portée : le plus proche et sa distance', async () => {
    expect(await (await post(at(-0.01))).json()).toEqual({ here: [], nearest: { name: 'Café 1', path: '/fr/belgique/liege/cafe-1/', meters: 1223 }, vague: false });
  });

  it('position trop imprécise (même seuil que la confirmation de visite) : rien n’est proposé', async () => {
    expect(await (await post(at(0.001, 151))).json()).toEqual({ here: [], nearest: null, vague: true });
    expect(((await (await post(at(0.001, 150))).json()) as any).here[0].name).toBe('Café 1');
  });

  it('corps invalide : 400', async () => {
    for (const body of ['pas du json', {}, { lat: LIEGE.lat, lon: LIEGE.lon }, { ...at(0), lat: 91 }, { ...at(0), lon: 'x' }, { ...at(0), accuracy: -1 }]) {
      expect((await post(body)).status, JSON.stringify(body)).toBe(400);
    }
  });

  it('invité ou session expirée : 401, pas la page de connexion (le scanner propose de se reconnecter)', async () => {
    await expect(post(at(0.001), null)).rejects.toMatchObject({ response: { status: 401 } });
  });

  it('n’écrit rien en base', async () => {
    const before = await rows();
    await post(at(0.001));
    await post(at(-0.01));
    expect(await rows()).toEqual(before);
    expect(before.length).toBeGreaterThan(10);
  });
});
