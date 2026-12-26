import { env } from 'cloudflare:workers';
import { beforeEach, describe, expect, it } from 'vitest';
import { eq } from 'drizzle-orm';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { addVisit } from '../../src/domain/collection';
import { balance } from '../../src/domain/woffees';
import { visitTicket } from '../../src/domain/ticket';
import { todayInBrussels } from '../../src/domain/secret-stickers';
import { POST as postVisit } from '../../src/pages/api/visits';
import { POST as postNote } from '../../src/pages/api/visits/[id]/note';
import { apiCtx, LIEGE, seedUser, seedWorld } from '../helpers/fixtures';

// Note et photo ajoutées depuis le ticket de tampon, une fois le passage enregistré : privées, facultatives, jamais récompensées.
const JPEG = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 0, 0x10, 0x4a, 0x46, 0x49, 0x46, 0, 1, 1, 0, 0, 1]);
const photo = () => new File([JPEG], 'a.jpg', { type: 'image/jpeg' });
let db: Db;
let u1: Awaited<ReturnType<typeof seedUser>>, u2: Awaited<ReturnType<typeof seedUser>>;
let visitId: string;
beforeEach(async () => {
  db = await seedWorld(2);
  await db.update(s.cafes).set({ status: 'published' });
  u1 = await seedUser(db, 'u1');
  u2 = await seedUser(db, 'u2');
  visitId = (await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01', position: { ...LIEGE, accuracy: 10 } })).id;
});

const req = (fields: Record<string, string | File>, json = true) => {
  const fd = new FormData();
  for (const [k, v] of Object.entries(fields)) fd.set(k, v);
  return new Request('https://wheres.coffee/api/visits/x/note/', { method: 'POST', body: fd, headers: json ? { accept: 'application/json' } : {} });
};
const stored = async () => (await db.select().from(s.visits).where(eq(s.visits.id, visitId)).get())!;

describe('note et photo ajoutées après le tampon', () => {
  it('complètent le passage sans toucher à sa date, à sa confirmation ni aux woffees', async () => {
    const [before, was] = [await balance(db, 'u1'), await stored()];
    const res = await postNote(apiCtx(req({ note: '  Un filtre, au comptoir.  ', photo: photo() }), u1, { id: visitId }));
    expect(await res.json()).toEqual({ ok: true });
    const now = await stored();
    expect(now.notePrivate).toBe('Un filtre, au comptoir.');
    expect(await env.MEDIA.head(now.photoR2Key!)).not.toBeNull();
    expect([now.visitedOn, now.confirmation, +now.confirmedAt!, now.drink]).toEqual([was.visitedOn, was.confirmation, +was.confirmedAt!, was.drink]);
    expect(await balance(db, 'u1')).toBe(before);
    expect(await db.select().from(s.visits)).toHaveLength(1);
  });

  it('un champ vide ne retire rien ; une nouvelle photo remplace l’ancienne, effacée du stockage', async () => {
    await postNote(apiCtx(req({ note: 'Première note.', photo: photo() }), u1, { id: visitId }));
    const old = (await stored()).photoR2Key!;
    await postNote(apiCtx(req({ note: '   ' }), u1, { id: visitId }));
    expect([(await stored()).notePrivate, (await stored()).photoR2Key]).toEqual(['Première note.', old]);
    await postNote(apiCtx(req({ photo: photo() }), u1, { id: visitId }));
    const next = (await stored()).photoR2Key!;
    expect(next).not.toBe(old);
    expect([await env.MEDIA.head(old), (await stored()).notePrivate]).toEqual([null, 'Première note.']);
    expect(await env.MEDIA.head(next)).not.toBeNull();
  });

  it('refusées pour le passage d’un autre membre (photo non gardée), une note trop longue, un fichier qui n’est pas une photo, et sans session', async () => {
    const files = async () => (await env.MEDIA.list({ prefix: 'visits/u2/' })).objects.length;
    const was = await stored(); // la base est partagée par les tests du fichier
    expect((await postNote(apiCtx(req({ note: 'pas à moi', photo: photo() }), u2, { id: visitId }))).status).toBe(404);
    expect(await files()).toBe(0);
    expect((await postNote(apiCtx(req({ note: 'x'.repeat(2001) }), u1, { id: visitId }))).status).toBe(422);
    expect((await postNote(apiCtx(req({ photo: new File(['<svg/>'], 'a.jpg', { type: 'image/jpeg' }) }), u1, { id: visitId }))).status).toBe(422);
    await expect(postNote(apiCtx(req({ note: 'x' }), null, { id: visitId }))).rejects.toMatchObject({ response: { status: 401 } });
    expect([(await stored()).notePrivate, (await stored()).photoR2Key]).toEqual([was.notePrivate, was.photoR2Key]);
  });

  it('sans JS : 303 vers `next`, chemin interne seulement', async () => {
    const res = await postNote(apiCtx(req({ note: 'ok', next: '/fr/belgique/liege/cafe-1/?visite=confirmed&ticket=1-2-x#ticket' }, false), u1, { id: visitId }));
    // `note=ok` : le ticket revient avec le volet ouvert et sa confirmation. Rien d'enregistré, rien d'annoncé.
    expect([res.status, res.headers.get('location')]).toEqual([303, '/fr/belgique/liege/cafe-1/?visite=confirmed&ticket=1-2-x&note=ok#ticket']);
    const empty = await postNote(apiCtx(req({ note: '  ', next: '/fr/belgique/liege/cafe-1/?visite=confirmed&ticket=1-2-x#ticket' }, false), u1, { id: visitId }));
    expect(empty.headers.get('location')).toBe('/fr/belgique/liege/cafe-1/?visite=confirmed&ticket=1-2-x#ticket');
    const out = await postNote(apiCtx(req({ note: 'ok', next: 'https://ailleurs.example/' }, false), u1, { id: visitId }));
    expect(out.headers.get('location')).toBe('/fr/passport/journal/?note=ok');
  });

  it('la note déjà saisie préremplit le ticket rendu par le serveur, jamais la réponse JSON du tampon', async () => {
    await postNote(apiCtx(req({ note: 'Un filtre, au comptoir.' }), u1, { id: visitId }));
    const at = [new Date(0), new Date(1)] as const;
    expect((await visitTicket(db, 'u1', 'k1', ...at, 'fr', visitId)).visit).toMatchObject({ id: visitId, note: 'Un filtre, au comptoir.' });
    expect((await visitTicket(db, 'u2', 'k1', ...at, 'fr', visitId)).visit).toBeNull();
    // Second tampon le même jour : même passage, la réponse JSON le nomme sans sa note.
    const fd = new FormData();
    for (const [k, v] of Object.entries({ cafeId: 'k1', visitedOn: '2026-12-01' })) fd.set(k, v);
    const res = await postVisit(apiCtx(new Request('https://wheres.coffee/api/visits/', { method: 'POST', body: fd, headers: { accept: 'application/json' } }), u1));
    const text = await res.text();
    expect(JSON.parse(text).ticket.visit).toEqual({ id: visitId, drink: null });
    expect(text).not.toContain('Un filtre');
  });
});

// « Rebonjour ! » par la route du tampon : c'est elle qui relie le retour constaté par addVisit à l'attribution du sticker.
describe('retour le même jour, par la route', () => {
  const today = todayInBrussels();
  const post = async (here: boolean) => {
    const fd = new FormData();
    const fields: Record<string, string> = { cafeId: 'k1', visitedOn: today, ...(here ? { lat: String(LIEGE.lat + 0.001), lon: String(LIEGE.lon), accuracy: '5' } : {}) };
    for (const [k, v] of Object.entries(fields)) fd.set(k, v);
    const res = await postVisit(apiCtx(new Request('https://wheres.coffee/api/visits/', { method: 'POST', body: fd, headers: { accept: 'application/json' } }), u1));
    return (await res.json()) as { back: boolean; newBadges: string[]; visit: { id: string; confirmedAt: number } };
  };

  it('second tampon confirmé 121 minutes après le premier : le sticker et 50 woffees, une seule fois, sans toucher à l’heure du premier', async () => {
    const first = new Date(Date.now() - 121 * 60_000);
    await db.insert(s.visits).values({ id: 'v-jour', userId: 'u1', cafeId: 'k1', visitedOn: today, confirmation: 'confirmed', createdAt: first, confirmedAt: first });
    // Un geste sans position : pas un retour. Il verse au passage ce que ce compte attendait déjà (stickers, série, quête).
    const noted = await post(false);
    expect(noted.back).toBe(false);
    expect(noted.newBadges).not.toContain('rebonjour');
    const was = await balance(db, 'u1');
    const won = await post(true);
    expect(won.back).toBe(true);
    expect(won.newBadges).toEqual(['rebonjour']);
    expect(won.visit).toMatchObject({ id: 'v-jour', confirmedAt: +first });
    expect(await balance(db, 'u1') - was).toBe(50);
    // Réponse perdue, nouvel essai : toujours un retour, plus rien à gagner.
    const again = await post(true);
    expect(again.back).toBe(true);
    expect(again.newBadges).toEqual([]);
    expect(await balance(db, 'u1') - was).toBe(50);
    expect(await db.select().from(s.visits).where(eq(s.visits.visitedOn, today))).toHaveLength(1);
  });
});
