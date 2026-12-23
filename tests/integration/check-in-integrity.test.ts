import { env } from 'cloudflare:workers';
import { beforeEach, describe, expect, it } from 'vitest';
import { eq } from 'drizzle-orm';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { evaluateBadges } from '../../src/domain/badges';
import { addVisit, confirmationFor } from '../../src/domain/collection';
import { addDays, todayInBrussels } from '../../src/domain/secret-stickers';
import { balance, WOFFEE_RULES } from '../../src/domain/woffees';
import { POST as postVisit } from '../../src/pages/api/visits';
import { apiCtx, LIEGE, seedUser, seedWorld } from '../helpers/fixtures';

const at = (i: number) => ({ lat: LIEGE.lat + i * 0.001, lon: LIEGE.lon, accuracy: 10 });
const JPEG = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 0, 0x10, 0x4a, 0x46, 0x49, 0x46, 0, 1, 1, 0, 0, 1]);
const today = todayInBrussels();

let db: Db;
beforeEach(async () => {
  db = await seedWorld(3);
  await db.delete(s.user);
  await db.update(s.cafes).set({ status: 'published' });
  await seedUser(db, 'u1');
});

async function post(fields: Record<string, string | number | File>) {
  const fd = new FormData();
  for (const [k, v] of Object.entries(fields)) fd.set(k, v instanceof File ? v : String(v));
  const res = await postVisit(apiCtx(new Request('https://wheres.coffee/api/visits/', { method: 'POST', body: fd, headers: { accept: 'application/json' } }), await seedUser(db, 'u1')));
  return await res.json() as { confirmed: boolean; visit: { visitedOn: string }; ticket: { status: string } };
}

describe('un tampon constate un passage du jour', () => {
  it('aujourd’hui, sur place : confirmé', async () => {
    expect(await post({ cafeId: 'k1', visitedOn: today, ...at(1) })).toMatchObject({ confirmed: true, ticket: { status: 'confirmed' } });
  });

  it('une autre date, même avec la position du comptoir : visite notée, jamais un tampon', async () => {
    for (const n of [-1, -2]) {
      const day = addDays(today, n);
      const r = await post({ cafeId: 'k1', visitedOn: day, ...at(1) });
      expect(r, day).toMatchObject({ confirmed: false, visit: { visitedOn: day }, ticket: { status: 'past' } });
    }
    expect(await balance(db, 'u1')).toBe(WOFFEE_RULES.declaredVisit + WOFFEE_RULES.badge); // aucun gain de tampon, et la visite notée une fois par café
  });

  it('demain : refusé, rien n’est écrit', async () => {
    const fd = new FormData();
    fd.set('cafeId', 'k1'); fd.set('visitedOn', addDays(today, 1));
    const res = await postVisit(apiCtx(new Request('https://wheres.coffee/api/visits/', { method: 'POST', body: fd }), await seedUser(db, 'u1')));
    expect(res.status).toBe(422);
    expect(await db.select().from(s.visits)).toHaveLength(0);
  });

  it('café définitivement fermé : visite notée', async () => {
    await db.update(s.cafes).set({ status: 'closed' }).where(eq(s.cafes.id, 'k2'));
    expect(await post({ cafeId: 'k2', visitedOn: today, ...at(2) })).toMatchObject({ confirmed: false, ticket: { status: 'past' } });
  });

  it('précision négative ou coordonnées hors du globe : pas une position', () => {
    const cafe = { lat: at(1).lat, lon: at(1).lon };
    expect(confirmationFor(cafe, { ...at(1), accuracy: -1 })).toBe('declared');
    expect(confirmationFor(cafe, { ...at(1), lon: at(1).lon + 360 })).toBe('declared');
  });
});

describe('sticker et woffees écrits ensemble', () => {
  it('panne pendant le crédit : ni sticker ni woffees, puis tout revient à l’essai suivant', async () => {
    await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: today });
    const before = await balance(db, 'u1');
    await env.DB.exec("CREATE TRIGGER panne BEFORE INSERT ON woffee_ledger WHEN NEW.reason = 'badge' BEGIN SELECT RAISE(ABORT, 'panne'); END");
    try {
      await expect(evaluateBadges(db, 'u1')).rejects.toThrow();
      expect(await db.select().from(s.userBadges)).toEqual([]);
    } finally { await env.DB.exec('DROP TRIGGER panne'); }
    const r = await evaluateBadges(db, 'u1');
    expect(r.newly).toContain('first-sip');
    expect(r.woffees).toBe(WOFFEE_RULES.badge);
    expect(await balance(db, 'u1')).toBe(before + WOFFEE_RULES.badge);
  });

  it('deux évaluations simultanées : chaque sticker n’est annoncé et payé qu’une fois', async () => {
    await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: today });
    const rs = await Promise.all([1, 2, 3].map(() => evaluateBadges(db, 'u1')));
    const all = rs.flatMap((r) => r.newly);
    expect(all.sort()).toEqual([...new Set(all)].sort());
    expect(rs.reduce((n, r) => n + r.woffees, 0)).toBe(WOFFEE_RULES.badge);
  });
});

describe('photo remplacée', () => {
  it('le même jour, la nouvelle photo remplace l’ancienne, effacée du stockage', async () => {
    const key = async () => (await db.select({ k: s.visits.photoR2Key }).from(s.visits).get())!.k!;
    const photo = () => new File([JPEG], 'a.jpg', { type: 'image/jpeg' });
    await post({ cafeId: 'k1', visitedOn: today, photo: photo() });
    const old = await key();
    await post({ cafeId: 'k1', visitedOn: today, photo: photo() });
    expect(await key()).not.toBe(old);
    expect(await env.MEDIA.head(await key())).not.toBeNull();
    expect(await env.MEDIA.head(old)).toBeNull();
    await post({ cafeId: 'k1', visitedOn: today, note: 'sans photo' }); // la photo reste
    expect(await env.MEDIA.head(await key())).not.toBeNull();
  });
});

it('photo de visite : la position qu’elle porte n’arrive pas dans le stockage', async () => {
  const photo = new File([JPEG, '<x exif:GPSLatitude="50,38.4N"/>'], 'p.jpg');
  await post({ cafeId: 'k1', visitedOn: today, photo });
  const { photoR2Key } = (await db.select({ photoR2Key: s.visits.photoR2Key }).from(s.visits).get())!;
  const stored = await (await env.MEDIA.get(photoR2Key!))!.text();
  expect(stored).toContain('exif:GPSLatitude');
  expect(stored).not.toContain('50,38');
});
