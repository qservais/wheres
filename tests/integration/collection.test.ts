import { env } from 'cloudflare:workers';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { addVisit, cityProgress, confirmationFor, listVisits, toggleFavorite } from '../../src/domain/collection';
import { POST as postVisit } from '../../src/pages/api/visits';
import { POST as postFavorite } from '../../src/pages/api/favorites';
import { GET as getPhoto } from '../../src/pages/api/visits/[id]/photo';
import { apiCtx, LIEGE, seedUser, seedWorld } from '../helpers/fixtures';

const cafe1 = { lat: LIEGE.lat + 0.001, lon: LIEGE.lon }; // coordonnées de k1
const north = (m: number) => ({ lat: cafe1.lat + m / 111_195, lon: cafe1.lon });
const JPEG = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 0, 0x10, 0x4a, 0x46, 0x49, 0x46, 0, 1, 1, 0, 0, 1]);

let db: Db;
let u1: Awaited<ReturnType<typeof seedUser>>;
beforeEach(async () => {
  db = await seedWorld(12);
  u1 = await seedUser(db, 'u1');
  await seedUser(db, 'u2');
});

function visitRequest(fields: Record<string, string | File>, json = true) {
  const fd = new FormData();
  for (const [k, v] of Object.entries(fields)) fd.set(k, v);
  return new Request('https://wheres.coffee/api/visits/', { method: 'POST', body: fd, headers: json ? { accept: 'application/json' } : {} });
}

describe('confirmation de visite (position ponctuelle)', () => {
  it('100 m, accuracy 20 → confirmed', () => {
    expect(confirmationFor(cafe1, { ...north(100), accuracy: 20 })).toBe('confirmed');
  });
  it('400 m → declared', () => {
    expect(confirmationFor(cafe1, { ...north(400), accuracy: 10 })).toBe('declared');
  });
  it('sans position, position refusée ou accuracy > 150 → declared sans erreur (Review Focus 5)', async () => {
    expect(confirmationFor(cafe1, null)).toBe('declared');
    expect(confirmationFor(cafe1, { ...north(10), accuracy: 400 })).toBe('declared');
    expect(confirmationFor(cafe1, { lat: NaN, lon: NaN, accuracy: NaN })).toBe('declared');
    const v = await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01', position: { ...north(10), accuracy: 400 } });
    expect(v.confirmation).toBe('declared');
    const res = await postVisit(apiCtx(visitRequest({ cafeId: 'k1', visitedOn: '2026-12-02' }), u1));
    expect(res.status).toBe(200);
    expect((await res.json() as any).visit.confirmation).toBe('declared');
  });
});

describe('vie privée', () => {
  it('aucune colonne ni log ne contient la latitude de l’utilisateur', async () => {
    const spies = (['log', 'info', 'warn', 'error', 'debug'] as const).map((m) => vi.spyOn(console, m));
    const pos = { lat: 50.6339876, lon: 5.5797123, accuracy: 12 };
    const res = await postVisit(apiCtx(visitRequest({ cafeId: 'k1', visitedOn: '2026-12-03', lat: String(pos.lat), lon: String(pos.lon), accuracy: '12' }), u1));
    expect(res.status).toBe(200);
    for (const spy of spies) {
      expect(JSON.stringify(spy.mock.calls)).not.toContain('50.6339876');
      spy.mockRestore();
    }
    const tables = (await env.DB.prepare("SELECT name FROM sqlite_master WHERE type='table'").all<{ name: string }>()).results;
    for (const { name } of tables) {
      const rows = await env.DB.prepare(`SELECT * FROM "${name}"`).all();
      expect(JSON.stringify(rows.results), name).not.toContain('50.6339876');
    }
  });

  it('note_private n’apparaît pas dans la réponse de l’API', async () => {
    const res = await postVisit(apiCtx(visitRequest({ cafeId: 'k1', visitedOn: '2026-12-04', note: 'note-tres-secrete' }), u1));
    expect(await res.text()).not.toContain('note-tres-secrete');
    const [row] = await listVisits(db, 'u1');
    expect(row.notePrivate).toBe('note-tres-secrete'); // visible pour son auteur seulement
  });
});

describe('photo de visite', () => {
  it('> 8 Mo → 422', async () => {
    const big = new Uint8Array(8 * 1024 * 1024 + 1);
    big.set(JPEG);
    const res = await postVisit(apiCtx(visitRequest({ cafeId: 'k1', photo: new File([big], 'a.jpg', { type: 'image/jpeg' }) }), u1));
    expect(res.status).toBe(422);
  });
  it('hors jpeg/png/webp/heic → 422, même avec un type déclaré trompeur', async () => {
    const gif = new File([new TextEncoder().encode('GIF89a......')], 'a.jpg', { type: 'image/jpeg' });
    expect((await postVisit(apiCtx(visitRequest({ cafeId: 'k1', photo: gif }), u1))).status).toBe(422);
  });
  it('jpeg valide → R2 visits/{userId}/…, servi à son auteur seulement', async () => {
    const res = await postVisit(apiCtx(visitRequest({ cafeId: 'k1', visitedOn: '2026-12-05', photo: new File([JPEG], 'a.jpg', { type: 'image/jpeg' }) }), u1));
    expect(res.status).toBe(200);
    const { visit } = await res.json() as any;
    const row = await env.DB.prepare('SELECT photo_r2_key k FROM visits WHERE id = ?').bind(visit.id).first<{ k: string }>();
    expect(row!.k).toMatch(/^visits\/u1\//);
    expect(await env.MEDIA.head(row!.k)).not.toBeNull();
    const own = await getPhoto(apiCtx(new Request('https://wheres.coffee/api/visits/x/photo/'), u1, { id: visit.id }));
    expect(own.status).toBe(200);
    expect(own.headers.get('cache-control')).toBe('private, no-cache'); // gardée par son navigateur, revalidée à chaque fois
    const again = (user: any) => getPhoto(apiCtx(new Request('https://wheres.coffee/api/visits/x/photo/', { headers: { 'if-none-match': own.headers.get('etag')! } }), user, { id: visit.id }));
    const same = await again(u1);
    expect([same.status, await same.text()]).toEqual([304, '']);
    expect((await again({ id: 'u2' })).status).toBe(404); // connaître l'empreinte ne suffit pas
    const other = await getPhoto(apiCtx(new Request('https://wheres.coffee/api/visits/x/photo/'), { id: 'u2' }, { id: visit.id }));
    expect(other.status).toBe(404);
  });
});

describe('historique et favoris', () => {
  it('une seule visite par café et par jour : le doublon est fusionné', async () => {
    await addVisit(db, 'u1', { cafeId: 'k2', visitedOn: '2026-12-10' });
    const v = await addVisit(db, 'u1', { cafeId: 'k2', visitedOn: '2026-12-10', notePrivate: 'deuxième', position: { ...north(1000), accuracy: 5 } });
    const all = await db.select().from(s.visits).where((await import('drizzle-orm')).eq(s.visits.cafeId, 'k2'));
    expect(all).toHaveLength(1);
    expect(v.notePrivate).toBe('deuxième');
  });

  it('un café brouillon ne peut être ni visité ni mis en favori', async () => {
    await db.insert(s.cafes).values({ id: 'kd', cityId: 'lg', slug: 'brouillon', name: 'B', address: 'A', lat: 0, lon: 0, status: 'draft', createdAt: new Date(), updatedAt: new Date() }).onConflictDoNothing();
    await expect(addVisit(db, 'u1', { cafeId: 'kd', visitedOn: '2026-12-10' })).rejects.toThrow();
    await expect(toggleFavorite(db, 'u1', 'kd')).rejects.toThrow();
  });

  it('toggleFavorite bascule, l’API redirige vers next (sans JS)', async () => {
    expect(await toggleFavorite(db, 'u1', 'k3')).toBe(true);
    expect(await toggleFavorite(db, 'u1', 'k3')).toBe(false);
    const fd = new FormData();
    fd.set('cafeId', 'k3');
    fd.set('next', 'https://evil.example/');
    const res = await postFavorite(apiCtx(new Request('https://wheres.coffee/api/favorites/', { method: 'POST', body: fd }), u1));
    expect(res.status).toBe(303);
    expect(res.headers.get('location')).toBe('/fr/favorites/'); // next externe ignoré
  });

  it('cityProgress : cafés distincts de la liste de référence', async () => {
    await seedUser(db, 'u3');
    for (const [cafeId, d] of [['k1', '2026-12-01'], ['k1', '2026-12-02'], ['k5', '2026-12-02']]) await addVisit(db, 'u3', { cafeId, visitedOn: d });
    expect(await cityProgress(db, 'u3', 'liege')).toEqual({ visited: 2, total: 12 });
    expect(await cityProgress(db, 'u2', 'liege')).toEqual({ visited: 0, total: 12 });
    expect(await cityProgress(db, 'u3', 'atlantide')).toBeNull();
  });

  it('sans session, l’API répond 401 à un appel de script', async () => {
    await expect(postVisit(apiCtx(visitRequest({ cafeId: 'k1' }), null))).rejects.toMatchObject({ response: { status: 401 } });
  });
});
