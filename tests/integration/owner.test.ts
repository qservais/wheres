import { env } from 'cloudflare:workers';
import { beforeEach, describe, expect, it } from 'vitest';
import { eq } from 'drizzle-orm';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { OPS_ACTOR } from '../../src/domain/audit';
import { getCafe } from '../../src/domain/cafes';
import { claimsOf, createClaim, decideClaim, decideEdit, managedCafes } from '../../src/domain/claims';
import { loadOwned } from '../../src/domain/owner';
import { addVisit, toggleFavorite } from '../../src/domain/collection';
import { POST as postOwner } from '../../src/pages/api/owner/[cafe]';
import { GET as getVisitPhoto } from '../../src/pages/api/visits/[id]/photo';
import { GET as getMedia } from '../../src/pages/media/[...key].webp';
import { GET as getOg } from '../../src/pages/media/[...key].jpg';
import { ogKey } from '../../src/domain/cafes';
import { apiCtx, seedUser, seedWorld } from '../helpers/fixtures';

const JPEG = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 0, 0x10, 0x4a, 0x46, 0x49, 0x46, 0, 1, 1, 0, 0, 1]);
const owner = { id: 'own', email: 'own@example.com', role: 'user' };

let db: Db;
beforeEach(async () => {
  await reset();
  db = await seedWorld(2);
  await seedUser(db, 'own');
  await seedUser(db, 'u2');
  const c = await createClaim(db, 'own', 'k1', { role: 'Propriétaire', proEmail: 'own@cafe.be', proofType: 'phone_callback', proofRef: '+3241234567' });
  await decideClaim(db, OPS_ACTOR, c.id, 'verified');
});

function post(cafe: string, fields: Record<string, string | File>) {
  const fd = new FormData();
  for (const [k, v] of Object.entries(fields)) fd.set(k, v);
  return postOwner(apiCtx(new Request(`https://wheres.coffee/api/owner/${cafe}/`, { method: 'POST', body: fd }), owner, { cafe }));
}

describe('espace propriétaire', () => {
  it('le manager de A qui POSTe sur B reçoit 403, sans écriture (Review Focus 3)', async () => {
    const before = await db.select().from(s.cafes).where(eq(s.cafes.id, 'k2')).get();
    for (const fields of <Record<string, string | File>[]>[
      { section: 'infos', name: 'Piraté', website: 'https://pirate.example' },
      { section: 'hours', 'opens-0': '08:00', 'closes-0': '18:00' },
      { section: 'exception', date: '2026-12-24', closed: 'on' },
      { section: 'photo', rights: 'on', photo: new File([JPEG], 'p.jpg') },
    ]) {
      await expect(post('k2', fields)).rejects.toMatchObject({ response: { status: 403 } });
    }
    expect(await db.select().from(s.cafes).where(eq(s.cafes.id, 'k2')).get()).toEqual(before);
    expect(await db.select().from(s.editRequests)).toHaveLength(0);
    expect(await db.select().from(s.openingHours)).toHaveLength(0);
    expect(await db.select().from(s.openingExceptions)).toHaveLength(0);
    expect((await env.MEDIA.list({ prefix: 'owner/' })).objects).toHaveLength(0);
  });

  it('un changement de nom crée une edit_request et la fiche publique ne change pas', async () => {
    const res = await post('k1', { section: 'infos', name: 'Café Nouveau Nom', address: 'Rue 1', phone: '+32 4 222 33 44' });
    expect(res.headers.get('location')).toContain('ok=attente');
    const reqs = await db.select().from(s.editRequests);
    expect(reqs.find((r) => r.field === 'name')).toMatchObject({ status: 'pending', sensitive: true, oldValue: 'Café 1', newValue: 'Café Nouveau Nom' });
    expect(reqs.find((r) => r.field === 'phone')).toMatchObject({ status: 'approved', sensitive: false });
    expect(reqs.some((r) => r.field === 'address')).toBe(false); // inchangée
    const pub = await getCafe(db, 'liege', 'cafe-1');
    expect(pub?.name).toBe('Café 1');
    expect(pub?.phone).toBe('+32 4 222 33 44'); // factuel : appliqué tout de suite
    expect(pub?.sources.some((x) => x.field === 'phone' && x.type === 'owner')).toBe(true);
    expect(await db.select().from(s.auditLog).where(eq(s.auditLog.action, 'owner.edit_requested'))).toHaveLength(1);

    const nameReq = reqs.find((r) => r.field === 'name')!;
    await decideEdit(db, env.MEDIA, OPS_ACTOR, nameReq.id, 'approved');
    expect((await getCafe(db, 'liege', 'cafe-1'))?.name).toBe('Café Nouveau Nom');
  });

  it('une exception « fermé » s’affiche sur la fiche', async () => {
    await post('k1', { section: 'exception', date: soon(0), closed: 'on', note: 'Réveillon' });
    const pub = await getCafe(db, 'liege', 'cafe-1');
    expect(pub?.exceptions).toEqual([{ date: soon(0), closed: true, opens: null, closes: null, note: 'Réveillon', source: null }]);
  });

  it('une exception corrigée remplace celle du même jour', async () => {
    await post('k1', { section: 'exception', date: soon(7), closed: 'on' });
    await post('k1', { section: 'exception', date: soon(8), closed: 'on' });
    await post('k1', { section: 'exception', date: soon(7), opens: '10:00', closes: '16:00' });
    expect((await getCafe(db, 'liege', 'cafe-1'))?.exceptions.map((e) => [e.date, e.closed, e.opens])).toEqual([[soon(7), false, '10:00'], [soon(8), true, null]]);
  });

  it('horaires : deux créneaux par jour gardés, chevauchement refusé', async () => {
    const two = [{ weekday: 0, opens: '10:00', closes: '15:00' }, { weekday: 0, opens: '17:00', closes: '19:00' }];
    const send = (opens2: string) => post('k1', { section: 'hours', 'opens-0': '10:00', 'closes-0': '15:00', 'opens-0-2': opens2, 'closes-0-2': '19:00' });
    await send('17:00');
    expect((await getCafe(db, 'liege', 'cafe-1'))?.hours).toEqual(two);
    expect((await send('14:00')).headers.get('location')).toContain('erreur=');
    expect((await getCafe(db, 'liege', 'cafe-1'))?.hours).toEqual(two);
  });

  it('fiche changée depuis l’ouverture : 409, rien n’est écrit ; à jour, ou sans `vu`, ça passe', async () => {
    const json = async (fields: Record<string, string>) => {
      const body = new FormData();
      for (const [k, v] of Object.entries(fields)) body.set(k, v);
      return postOwner(apiCtx(new Request('https://wheres.coffee/api/owner/k1/', { method: 'POST', body, headers: { accept: 'application/json' } }), owner, { cafe: 'k1' }));
    };
    const week = { section: 'hours', 'opens-0': '08:00', 'closes-0': '18:00' }, hours = async () => (await getCafe(db, 'liege', 'cafe-1'))?.hours;
    const empty = (await loadOwned(db, 'k1'))!.seen;
    expect((await json({ ...week, vu: empty.hours })).status).toBe(200);
    const before = await hours(), log = await db.$count(s.editRequests);
    expect((await json({ section: 'hours', 'opens-3': '10:00', 'closes-3': '12:00', vu: empty.hours })).status).toBe(409);
    expect(await hours()).toEqual(before);
    expect((await json({ ...week, 'opens-0': '09:00', 'opens-1': '09:00', 'closes-1': '12:00', vu: (await loadOwned(db, 'k1'))!.seen.hours })).status).toBe(200);
    expect(await hours()).toHaveLength(2);

    await db.update(s.cafes).set({ phone: '+32 4 000 00 00' }).where(eq(s.cafes.id, 'k1'));
    const late = await json({ section: 'infos', phone: '+32 4 111 11 11', name: 'Autre nom', vu: empty.infos });
    expect([late.status, ((await late.json()) as { error: string }).error]).toEqual([409, expect.stringContaining('Rien n’a été enregistré')]);
    expect((await db.select().from(s.cafes).where(eq(s.cafes.id, 'k1')).get())?.phone).toBe('+32 4 000 00 00');
    expect(await db.$count(s.editRequests)).toBe(log + 1); // la seconde semaine seulement
    expect((await json({ section: 'infos', phone: '+32 4 111 11 11', vu: (await loadOwned(db, 'k1'))!.seen.infos })).status).toBe(200);
    expect((await post('k1', { section: 'infos', phone: '+32 4 222 22 22', vu: empty.infos })).headers.get('location')).toContain('erreur=');
  });

  it('horaires : remplacés, source owner ; horaires invalides refusés sans écriture', async () => {
    await post('k1', { section: 'hours', 'opens-0': '08:00', 'closes-0': '17:30', 'opens-1': '09:00', 'closes-1': '18:00', 'closed-6': 'on', 'opens-6': '10:00' });
    expect((await getCafe(db, 'liege', 'cafe-1'))?.hours).toEqual([{ weekday: 0, opens: '08:00', closes: '17:30' }, { weekday: 1, opens: '09:00', closes: '18:00' }]);
    const bad = await post('k1', { section: 'hours', 'opens-0': '25:00', 'closes-0': '17:00' });
    expect(bad.headers.get('location')).toContain('erreur=');
    expect(await db.select().from(s.openingHours)).toHaveLength(2);
  });

  it('photo : R2 owner/ en attente, publiée seulement après modération', async () => {
    const noRights = await post('k1', { section: 'photo', photo: new File([JPEG], 'p.jpg') });
    expect(noRights.headers.get('location')).toContain('erreur=');
    await post('k1', { section: 'photo', rights: 'on', credit: 'Studio X', photo: new File([JPEG], 'p.jpg') });
    const [req] = await db.select().from(s.editRequests).where(eq(s.editRequests.field, 'photo'));
    expect(req.status).toBe('pending');
    expect(await db.select().from(s.cafeMedia)).toHaveLength(0);
    await decideEdit(db, env.MEDIA, OPS_ACTOR, req.id, 'approved');
    const [m] = await db.select().from(s.cafeMedia);
    expect(m).toMatchObject({ cafeId: 'k1', author: 'Studio X', platform: 'owner', status: 'active' });
    expect(m.r2Key).toMatch(/^cafes\/k1\/.+\.webp$/);
    expect((await env.MEDIA.list({ prefix: 'owner/' })).objects).toHaveLength(0);
    // L'URL publique sert bien la photo (route /media/[...key].webp).
    const res = await getMedia({ params: { key: m.r2Key.slice(0, -'.webp'.length) } } as never);
    expect(res.status).toBe(200);
    expect(res.headers.get('content-type')).toBe('image/jpeg');
    // Variante pas encore générée : repli sur l'original. Largeur hors liste : 404.
    expect((await getMedia({ params: { key: m.r2Key.replace('.webp', '.w320') } } as never)).status).toBe(200);
    expect((await getMedia({ params: { key: m.r2Key.replace('.webp', '.w999') } } as never)).status).toBe(404);
    // Variante de partage (.og.jpg) : repli sur l'original tant qu'elle n'est pas générée, puis servie telle quelle. Un autre .jpg : 404.
    const og = { params: { key: ogKey(m.r2Key).slice(0, -'.jpg'.length) } } as never;
    expect((await (await getOg(og)).arrayBuffer()).byteLength).toBe(JPEG.byteLength);
    await env.MEDIA.put(ogKey(m.r2Key), new Uint8Array(3), { httpMetadata: { contentType: 'image/jpeg' } });
    expect((await (await getOg(og)).arrayBuffer()).byteLength).toBe(3);
    expect((await getOg({ params: { key: m.r2Key.slice(0, -'.webp'.length) } } as never)).status).toBe(404);
  });

  it('photo HEIC refusée (non affichable une fois publiée)', async () => {
    const HEIC = new Uint8Array([0, 0, 0, 0x18, 0x66, 0x74, 0x79, 0x70, 0x68, 0x65, 0x69, 0x63, 0, 0, 0, 0]);
    const res = await post('k1', { section: 'photo', rights: 'on', photo: new File([HEIC], 'p.heic') });
    expect(res.headers.get('location')).toContain('erreur=');
  });

  it('lien Instagram : seul https:// est accepté (pas de javascript:)', async () => {
    const res = await post('k1', { section: 'infos', instagram: 'javascript:alert(1)' });
    expect(res.headers.get('location')).toContain('erreur=');
    expect((await db.select({ i: s.cafes.instagram }).from(s.cafes).where(eq(s.cafes.id, 'k1')).get())!.i ?? '').not.toContain('javascript');
  });

  it('le propriétaire ne peut lire ni visites, ni favoris, ni notes', async () => {
    await toggleFavorite(db, 'u2', 'k1');
    const v = await addVisit(db, 'u2', { cafeId: 'k1', visitedOn: '2026-12-10', notePrivate: 'note secrète', photoR2Key: 'visits/u2/x' });
    await env.MEDIA.put('visits/u2/x', JPEG);
    const view = JSON.stringify([await managedCafes(db, 'own'), await claimsOf(db, 'own')]);
    expect(view).not.toContain('note secrète');
    expect(view).not.toContain('u2');
    const photo = await getVisitPhoto(apiCtx(new Request('https://wheres.coffee/'), owner, { id: v.id }));
    expect(photo.status).toBe(404);
  });
});

/** Dates à venir : une date fixe finit par passer, et la fiche ne montre plus une exception passée. */
const soon = (days: number) => new Date(Date.now() + (days + 1) * 86_400_000).toISOString().slice(0, 10);

/** Le stockage persiste d'un test à l'autre dans un fichier : on repart de zéro. */
async function reset() {
  await env.DB.exec('PRAGMA foreign_keys = OFF');
  for (const t of ['business_claims', 'business_managers', 'edit_requests', 'audit_log', 'opening_hours', 'opening_exceptions', 'cafe_media', 'account', 'visits', 'favorites', 'field_sources', 'collection_items', 'cafes']) {
    await env.DB.prepare(`DELETE FROM ${t}`).run().catch(() => {});
  }
  const objs = await env.MEDIA.list();
  if (objs.objects.length) await env.MEDIA.delete(objs.objects.map((o) => o.key));
}
