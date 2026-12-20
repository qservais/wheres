import { beforeEach, describe, expect, it } from 'vitest';
import { eq } from 'drizzle-orm';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { exportAccount, deleteAccount } from '../../src/domain/account';
import { addVisit } from '../../src/domain/collection';
import { decideReport, deleteReview, listReports, listReviews, replyAsManager, reportReview, ReviewError, tagCounts, upsertReview } from '../../src/domain/reviews';
import { balance, WOFFEE_RULES } from '../../src/domain/woffees';
import { GET as getReviews, POST as postReview } from '../../src/pages/api/reviews/index';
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
  it('un signalement masque l’avis ; un double signalement ne compte qu’une fois ; rétabli, son auteur ne le re-masque pas', async () => {
    const { review } = await upsertReview(db, 'u1', { cafeId: 'k1', body: 'Bof' });
    await reportReview(db, review.id, 'u:u2', 'faux');
    await reportReview(db, review.id, 'u:u2', 'encore');
    expect(await listReviews(db, 'k1')).toEqual([]);
    expect(await db.select().from(s.reviewReports)).toHaveLength(1);
    expect(await listReports(db)).toEqual([expect.objectContaining({ id: review.id, reports: [expect.objectContaining({ reporter: 'u:u2', reason: 'faux' })] })]);

    await decideReport(db, 'claude-ops', review.id, 'restore');
    await reportReview(db, review.id, 'u:u2');
    expect(await listReviews(db, 'k1')).toHaveLength(1);
    await reportReview(db, review.id, 'a:autre');
    expect(await listReviews(db, 'k1')).toEqual([]);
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
