import { beforeEach, describe, expect, it } from 'vitest';
import { eq } from 'drizzle-orm';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { exportAccount, deleteAccount } from '../../src/domain/account';
import { addVisit } from '../../src/domain/collection';
import { blockAuthor, decideReport, deleteReview, listBlocked, listReports, listReviews, replyAsManager, reportReview, ReviewError, tagCounts, unblockMember, upsertReview } from '../../src/domain/reviews';
import { balance, WOFFEE_RULES } from '../../src/domain/woffees';
import { GET as getReviews, POST as postReview } from '../../src/pages/api/reviews/index';
import { POST as blockRoute } from '../../src/pages/api/reviews/[id]/block';
import { POST as reportRoute } from '../../src/pages/api/reviews/[id]/report';
import { env } from 'cloudflare:workers';
import { apiCtx, LIEGE, NOW, seedUser, seedWorld } from '../helpers/fixtures';

const at = (i: number) => ({ lat: LIEGE.lat + i * 0.001, lon: LIEGE.lon, accuracy: 10 });
const visitWoffees = WOFFEE_RULES.firstConfirmedVisit;

let db: Db;
beforeEach(async () => {
  db = await seedWorld(3);
  await db.batch([db.delete(s.user), db.delete(s.cafeLikes)]);
  for (const id of ['u1', 'u2', 'u3']) await seedUser(db, id);
  await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01', position: at(1) });
});

describe('avis', () => {
  it('refusé sans visite confirmée (403), accepté avec ; tags inconnus refusés', async () => {
    await addVisit(db, 'u2', { cafeId: 'k1', visitedOn: '2026-12-01' }); // déclarée seulement
    await expect(upsertReview(db, 'u2', { cafeId: 'k1', body: 'Super' })).rejects.toMatchObject({ status: 403 });
    await expect(upsertReview(db, 'u1', { cafeId: 'nope', body: 'Super' })).rejects.toMatchObject({ status: 404 });
    await expect(upsertReview(db, 'u1', { cafeId: 'k1', body: 'Super', tags: ['bon-cafe'] })).rejects.toMatchObject({ status: 422 });
    const { review, woffees } = await upsertReview(db, 'u1', { cafeId: 'k1', body: ' Très bon  flat white ', tags: ['espresso', 'wifi', 'wifi'] });
    expect(review).toMatchObject({ body: 'Très bon flat white', tags: ['espresso', 'wifi'], status: 'published' });
    expect(woffees).toBe(WOFFEE_RULES.firstReview);
  });

  it('filtre : lien, e-mail, téléphone, injure', async () => {
    for (const body of ['Voir www.exemple.be', 'https://x.y', 'cafe-liege.com top', 'écrivez à marie@ex.be', 'appelez le 0470 12 34 56', 'Le patron est un connard', 'Service de MERDE… non, CONNASSE', 'what a bitch', 'x'.repeat(281), '   ']) {
      await expect(upsertReview(db, 'u1', { cafeId: 'k1', body }), body).rejects.toMatchObject({ status: 422 });
    }
    await expect(upsertReview(db, 'u1', { cafeId: 'k1', body: 'Café réputé, ouvert de 8h à 17h. 3,50 € le flat.' })).resolves.toBeTruthy();
  });

  it('un seul avis par café : le deuxième envoi modifie le premier ; woffees une fois, annulés à la suppression, pas regagnés', async () => {
    const a = await upsertReview(db, 'u1', { cafeId: 'k1', body: 'Bien' });
    const b = await upsertReview(db, 'u1', { cafeId: 'k1', body: 'Très bien', tags: ['brunch'] });
    expect(b.review.id).toBe(a.review.id);
    expect(b.woffees).toBe(0);
    expect(await db.select().from(s.reviews)).toEqual([expect.objectContaining({ body: 'Très bien', tags: ['brunch'] })]);
    expect(await balance(db, 'u1')).toBe(visitWoffees + WOFFEE_RULES.firstReview);

    await expect(deleteReview(db, 'u2', a.review.id)).rejects.toMatchObject({ status: 404 });
    await deleteReview(db, 'u1', a.review.id);
    expect(await balance(db, 'u1')).toBe(visitWoffees);
    expect((await upsertReview(db, 'u1', { cafeId: 'k1', body: 'De retour' })).woffees).toBe(0);
    expect(await balance(db, 'u1')).toBe(visitWoffees);
  });

  it('liste publique : pseudo si profil public sinon « Membre », réponse du gérant, compteurs de tags', async () => {
    await addVisit(db, 'u2', { cafeId: 'k1', visitedOn: '2026-12-02', position: at(1) });
    await db.update(s.user).set({ handle: 'marie', profilePublic: true }).where(eq(s.user.id, 'u2'));
    const r1 = (await upsertReview(db, 'u1', { cafeId: 'k1', body: 'Calme', tags: ['wifi', 'calme-pour-travailler'] })).review;
    await upsertReview(db, 'u2', { cafeId: 'k1', body: 'Bon wifi', tags: ['wifi'] });
    await db.insert(s.businessManagers).values({ cafeId: 'k1', userId: 'u3', grantedAt: NOW });
    await replyAsManager(db, 'u3', r1.id, 'Merci !');
    const list = await listReviews(db, 'k1');
    expect(list.map((r) => [r.author, r.handle, r.reply?.body ?? null])).toEqual(expect.arrayContaining([['Membre', null, 'Merci !'], ['marie', 'marie', null]]));
    expect(await tagCounts(db, 'k1')).toEqual([{ tag: 'wifi', count: 2 }, { tag: 'calme-pour-travailler', count: 1 }]);
  });

  it('API : POST JSON puis GET avec « mine » ; 403 lisible sans visite', async () => {
    const post = (user: unknown) => {
      const fd = new FormData();
      fd.set('cafeId', 'k1'); fd.set('body', 'Top'); fd.append('tags', 'espresso'); fd.append('tags', 'matcha');
      return postReview(apiCtx(new Request('https://wheres.coffee/api/reviews/', { method: 'POST', body: fd, headers: { accept: 'application/json' } }), user));
    };
    const denied = await post({ id: 'u2' });
    expect(denied.status).toBe(403);
    expect(await denied.json()).toEqual({ error: expect.stringContaining('visite') });
    expect(await (await post({ id: 'u1' })).json()).toMatchObject({ woffees: WOFFEE_RULES.firstReview, review: { tags: ['espresso', 'matcha'] } });
    const got = await (await getReviews(apiCtx(new Request('https://wheres.coffee/api/reviews/?cafeId=k1'), { id: 'u1' }))).json() as any;
    expect(got).toMatchObject({ reviews: [{ body: 'Top', author: 'Membre' }], tags: [{ tag: 'espresso', count: 1 }, { tag: 'matcha', count: 1 }], mine: { body: 'Top' } });
  });
});

describe('signalements et modération', () => {
  it('le signalement d’un membre masque l’avis ; un double signalement ne compte qu’une fois ; rétabli, son auteur ne le re-masque pas', async () => {
    const { review } = await upsertReview(db, 'u1', { cafeId: 'k1', body: 'Bof' });
    await reportReview(db, review.id, 'u:u2', 'faux');
    await reportReview(db, review.id, 'u:u2', 'encore');
    expect(await listReviews(db, 'k1')).toEqual([]);
    expect(await db.select().from(s.reviewReports)).toHaveLength(1);
    expect(await listReports(db)).toEqual([expect.objectContaining({ id: review.id, reports: [expect.objectContaining({ reporter: 'u:u2', reason: 'faux' })] })]);

    await decideReport(db, 'claude-ops', review.id, 'restore');
    await reportReview(db, review.id, 'u:u2');
    expect(await listReviews(db, 'k1')).toHaveLength(1);
    await reportReview(db, review.id, 'u:u3');
    expect(await listReviews(db, 'k1')).toEqual([]);
  });

  it('sans compte : le signalement est gardé et arrive en file ops, mais l’avis reste en ligne', async () => {
    const { review } = await upsertReview(db, 'u1', { cafeId: 'k1', body: 'Bof' });
    await reportReview(db, review.id, 'a:anonyme', 'spam');
    await reportReview(db, review.id, 'a:autre');
    expect(await listReviews(db, 'k1')).toHaveLength(1);
    expect(await listReports(db)).toEqual([expect.objectContaining({ id: review.id, status: 'published', reports: [expect.objectContaining({ reporter: 'a:anonyme', reason: 'spam' }), expect.objectContaining({ reporter: 'a:autre' })] })]);
    // Examiné et gardé : il quitte la file ; un nouveau signalement sans compte l'y ramène, toujours sans le masquer.
    await decideReport(db, 'claude-ops', review.id, 'restore');
    expect(await listReports(db)).toEqual([]);
    await new Promise((r) => setTimeout(r, 5));
    await reportReview(db, review.id, 'a:encore');
    expect((await listReports(db)).map((r) => [r.id, r.status])).toEqual([[review.id, 'published']]);
    expect(await listReviews(db, 'k1')).toHaveLength(1);
  });

  it('remove retire l’avis, annule les woffees et journalise', async () => {
    const { review } = await upsertReview(db, 'u1', { cafeId: 'k1', body: 'Bof' });
    await reportReview(db, review.id, 'u:u2');
    await decideReport(db, 'claude-ops', review.id, 'remove');
    expect(await balance(db, 'u1')).toBe(visitWoffees);
    await expect(reportReview(db, review.id, 'u:u3')).rejects.toMatchObject({ status: 404 });
    const audit = await db.select().from(s.auditLog).where(eq(s.auditLog.entityId, review.id));
    expect(audit.map((a) => [a.action, (a.payload as any).woffees])).toEqual([['review.remove', -WOFFEE_RULES.firstReview]]);
  });

  it('route de signalement : anonyme avec cookie posé, JSON', async () => {
    const { review } = await upsertReview(db, 'u1', { cafeId: 'k1', body: 'Bof' });
    const res = await reportRoute(apiCtx(new Request(`https://wheres.coffee/api/reviews/${review.id}/report/`, { method: 'POST', body: new FormData(), headers: { accept: 'application/json' } }), null, { id: review.id }));
    expect(await res.json()).toEqual({ reported: true });
    expect(res.headers.get('set-cookie')).toMatch(/^wc_like=/);
    expect((await db.select().from(s.reviewReports))[0].reporter).toMatch(/^a:[0-9a-f]{64}$/);
    expect(await listReviews(db, 'k1')).toHaveLength(1); // sans session, rien n'est masqué
    // Le même appel par un membre connecté masque l'avis.
    await reportRoute(apiCtx(new Request(`https://wheres.coffee/api/reviews/${review.id}/report/`, { method: 'POST', body: new FormData(), headers: { accept: 'application/json' } }), { id: 'u2' }, { id: review.id }));
    expect(await listReviews(db, 'k1')).toEqual([]);
  });

  it('réponse : refusée à un non-gérant, une seule par avis', async () => {
    const { review } = await upsertReview(db, 'u1', { cafeId: 'k1', body: 'Bien' });
    await db.insert(s.businessManagers).values([{ cafeId: 'k2', userId: 'u2', grantedAt: NOW }, { cafeId: 'k1', userId: 'u3', grantedAt: NOW }]);
    await expect(replyAsManager(db, 'u2', review.id, 'Merci')).rejects.toMatchObject({ status: 403 });
    await replyAsManager(db, 'u3', review.id, 'Merci');
    await expect(replyAsManager(db, 'u3', review.id, 'Re-merci')).rejects.toBeInstanceOf(ReviewError);
    await expect(replyAsManager(db, 'u3', review.id, 'Re-merci')).rejects.toMatchObject({ status: 409 });
  });
});

describe('blocage d’un membre', () => {
  const bodies = async (cafeId: string, viewer?: string) => (await listReviews(db, cafeId, 50, viewer)).map((r) => r.body);
  let onK1: string, onK2: string;
  beforeEach(async () => {
    for (const cafeId of ['k1', 'k2']) await addVisit(db, 'u2', { cafeId, visitedOn: '2026-12-02', position: at(cafeId === 'k1' ? 1 : 2) });
    onK1 = (await upsertReview(db, 'u2', { cafeId: 'k1', body: 'Avis k1' })).review.id;
    onK2 = (await upsertReview(db, 'u2', { cafeId: 'k2', body: 'Avis k2' })).review.id;
  });

  it('bloquer signale l’avis concerné et masque tous les avis de l’auteur, pour le bloqueur seulement', async () => {
    expect(await blockAuthor(db, 'u1', onK1)).toEqual({ blocked: true });
    await blockAuthor(db, 'u1', onK1); // rejouable
    expect(await db.select().from(s.userBlocks)).toEqual([expect.objectContaining({ blockerId: 'u1', blockedId: 'u2' })]);
    // L'éditeur est prévenu : l'avis concerné est dans la file ops (donc masqué pour tous le temps de l'examen).
    expect(await listReports(db)).toEqual([expect.objectContaining({ id: onK1, reports: [expect.objectContaining({ reporter: 'u:u1' })] })]);
    // L'autre avis du membre bloqué : invisible pour le bloqueur, intact pour les autres (connectés ou non) et pour son auteur.
    expect(await bodies('k2', 'u1')).toEqual([]);
    for (const viewer of [undefined, 'u2', 'u3']) expect(await bodies('k2', viewer)).toEqual(['Avis k2']);
    // Rétabli par ops, l'avis signalé reste invisible pour le bloqueur.
    await decideReport(db, 'claude-ops', onK1, 'restore');
    expect(await bodies('k1', 'u1')).toEqual([]);
    expect(await bodies('k1')).toEqual(['Avis k1']);
    // Le blocage n'est pas réciproque.
    await upsertReview(db, 'u1', { cafeId: 'k1', body: 'Le mien' });
    expect(await bodies('k1', 'u2')).toEqual(['Le mien', 'Avis k1']);
  });

  it('débloquer réaffiche les avis ; la liste des bloqués ne montre le pseudo que si le profil est public', async () => {
    await blockAuthor(db, 'u1', onK2);
    expect(await listBlocked(db, 'u1')).toEqual([expect.objectContaining({ id: 'u2', name: 'Membre' })]);
    await db.update(s.user).set({ handle: 'marie', profilePublic: true }).where(eq(s.user.id, 'u2'));
    expect((await listBlocked(db, 'u1'))[0].name).toBe('marie');
    expect(await listBlocked(db, 'u2')).toEqual([]); // le bloqué ne voit rien
    await unblockMember(db, 'u3', 'u2'); // le blocage d'un autre ne se lève pas
    expect(await bodies('k1', 'u1')).toEqual([]);
    await unblockMember(db, 'u1', 'u2');
    await unblockMember(db, 'u1', 'inconnu'); // sans effet, sans erreur
    expect(await bodies('k1', 'u1')).toEqual(['Avis k1']);
    expect(await listBlocked(db, 'u1')).toEqual([]);
  });

  it('pas d’auto-blocage, avis inconnu ou retiré : rien n’est enregistré', async () => {
    const mine = (await upsertReview(db, 'u1', { cafeId: 'k1', body: 'Le mien' })).review.id;
    await expect(blockAuthor(db, 'u1', mine)).rejects.toMatchObject({ status: 422 });
    await expect(blockAuthor(db, 'u1', 'nope')).rejects.toMatchObject({ status: 404 });
    await decideReport(db, 'claude-ops', onK1, 'remove');
    await expect(blockAuthor(db, 'u1', onK1)).rejects.toMatchObject({ status: 404 });
    await expect(db.insert(s.userBlocks).values({ blockerId: 'u1', blockedId: 'u1', createdAt: NOW })).rejects.toThrow();
    expect(await db.select().from(s.userBlocks)).toEqual([]);
    expect(await db.select().from(s.reviewReports)).toEqual([]);
  });

  it('route : réservée aux membres connectés ; JSON, redirection, et GET /api/reviews filtré pour le bloqueur', async () => {
    const block = (user: unknown, accept?: string) => {
      const fd = new FormData();
      fd.set('next', '/fr/belgique/liege/cafe-2/');
      const req = new Request(`https://wheres.coffee/api/reviews/${onK2}/block/`, { method: 'POST', body: fd, headers: accept ? { accept } : {} });
      return blockRoute(apiCtx(req, user, { id: onK2 }));
    };
    await expect(block(null)).rejects.toMatchObject({ response: expect.objectContaining({ status: 401 }) });
    expect(await db.select().from(s.userBlocks)).toEqual([]);
    expect(await (await block({ id: 'u2' })).text()).toContain('toi-même');
    const res = await block({ id: 'u1' }, 'application/json');
    expect(await res.json()).toEqual({ blocked: true });
    expect(res.headers.get('cache-control')).toBe('private, no-store');
    const redirect = await block({ id: 'u1' });
    expect([redirect.status, redirect.headers.get('location')]).toEqual([303, '/fr/belgique/liege/cafe-2/?bloque=1']);
    const get = (user: unknown) => getReviews(apiCtx(new Request('https://wheres.coffee/api/reviews/?cafeId=k1'), user));
    expect(((await (await get({ id: 'u1' })).json()) as any).reviews).toEqual([]);
    expect(((await (await get(null)).json()) as any).reviews).toHaveLength(1);
  });

  it('suppression de compte : les blocages faits et reçus partent en cascade ; export : seulement ceux que le membre a faits', async () => {
    await addVisit(db, 'u3', { cafeId: 'k1', visitedOn: '2026-12-03', position: at(1) });
    const byU3 = (await upsertReview(db, 'u3', { cafeId: 'k1', body: 'Avis u3' })).review.id;
    await blockAuthor(db, 'u1', onK2); // u1 → u2
    await blockAuthor(db, 'u2', byU3); // u2 → u3
    expect((await exportAccount(db, 'u2'))?.blockedMembers).toEqual([expect.objectContaining({ memberId: 'u3' })]);
    expect((await exportAccount(db, 'u3'))?.blockedMembers).toEqual([]);
    await deleteAccount(db, env.MEDIA, 'u2');
    expect(await db.select().from(s.userBlocks)).toEqual([]);
    expect(await listBlocked(db, 'u1')).toEqual([]);
  });
});

describe('RGPD', () => {
  it('export : avis et signalements ; suppression : avis et signalements u: effacés, ceux des autres conservés', async () => {
    await addVisit(db, 'u2', { cafeId: 'k1', visitedOn: '2026-12-01', position: at(1) });
    const mine = (await upsertReview(db, 'u1', { cafeId: 'k1', body: 'Le mien' })).review;
    const theirs = (await upsertReview(db, 'u2', { cafeId: 'k1', body: 'Le sien' })).review;
    await reportReview(db, theirs.id, 'u:u1', 'spam');
    await reportReview(db, mine.id, 'u:u3');

    const data = await exportAccount(db, 'u1');
    expect(data?.reviews).toEqual([expect.objectContaining({ id: mine.id, body: 'Le mien' })]);
    expect(data?.reviewReports).toEqual([expect.objectContaining({ reviewId: theirs.id, reason: 'spam' })]);

    await deleteAccount(db, env.MEDIA, 'u1');
    expect((await db.select().from(s.reviews)).map((r) => r.id)).toEqual([theirs.id]);
    expect(await db.select().from(s.reviewReports)).toHaveLength(0); // le sien (u:u1) supprimé, celui sur mon avis parti en cascade
  });
});
