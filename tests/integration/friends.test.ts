import { beforeEach, describe, expect, it } from 'vitest';
import { eq } from 'drizzle-orm';
import { env } from 'cloudflare:workers';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { deleteAccount, exportAccount } from '../../src/domain/account';
import { addVisit } from '../../src/domain/collection';
import { acceptFriend, blockRequester, dropFriend, firstAmongFriends, friendBoard, friendsAt, friendsHereLine, friendState, listFriends, PENDING_MAX, pendingRequests, requestFriend, weekLabel } from '../../src/domain/friends';
import { leaderboard, monthStart } from '../../src/domain/leaderboard';
import { blockAuthor, unblockMember, upsertReview } from '../../src/domain/reviews';
import { visitTicket } from '../../src/domain/ticket';
import { POST as friendsRoute } from '../../src/pages/api/friends';
import { apiCtx, LIEGE, seedUser, seedWorld } from '../helpers/fixtures';

const at = (i: number) => ({ lat: LIEGE.lat + i * 0.001, lon: LIEGE.lon, accuracy: 10 });
const today = new Date().toLocaleDateString('en-CA', { timeZone: 'Europe/Brussels' });
/** Tampon : visite confirmée sur place, aujourd'hui. */
const stamp = (db: Db, userId: string, i: number) => addVisit(db, userId, { cafeId: `k${i}`, visitedOn: today, position: at(i) });

let db: Db;
let lea: Awaited<ReturnType<typeof seedUser>>, marc: Awaited<ReturnType<typeof seedUser>>;
beforeEach(async () => {
  db = await seedWorld(4);
  // La base est partagée par les tests du fichier : on repart de membres neufs.
  await db.delete(s.user);
  [lea, marc] = [await seedUser(db, 'lea'), await seedUser(db, 'marc')];
  for (const id of ['sam', 'nina']) await seedUser(db, id);
  for (const id of ['lea', 'marc', 'sam', 'nina']) await db.update(s.user).set({ handle: id }).where(eq(s.user.id, id));
});

/** Lea et l'autre deviennent amis ; renvoie l'identifiant de la ligne. */
async function befriend(other: string, from = 'lea') {
  const { id } = await requestFriend(db, from, other);
  await acceptFriend(db, other, id);
  return id;
}
const lists = async (userId: string) => {
  const l = await listFriends(db, userId);
  return { in: l.incoming.map((r) => r.handle), out: l.outgoing.map((r) => r.handle), friends: l.friends.map((r) => r.handle) };
};
const post = (fields: Record<string, string>, user: unknown, json = true) => {
  const body = new FormData();
  for (const [k, v] of Object.entries(fields)) body.set(k, v);
  return friendsRoute(apiCtx(new Request('https://wheres.coffee/api/friends/', { method: 'POST', body, headers: json ? { accept: 'application/json' } : {} }), user));
};

describe('amitié sur demande', () => {
  it('demande, puis acceptation : réciproque, et seulement alors', async () => {
    const r = await requestFriend(db, 'lea', ' @Marc ');
    expect(r.friends).toBe(false);
    expect(await lists('lea')).toEqual({ in: [], out: ['marc'], friends: [] });
    expect(await lists('marc')).toEqual({ in: ['lea'], out: [], friends: [] });
    expect(await pendingRequests(db, 'marc')).toBe(1);
    expect(await pendingRequests(db, 'lea')).toBe(0);
    await expect(acceptFriend(db, 'lea', r.id)).rejects.toMatchObject({ code: 'introuvable' }); // on n'accepte pas sa propre demande
    await expect(acceptFriend(db, 'sam', r.id)).rejects.toMatchObject({ code: 'introuvable' }); // ni celle d'un autre
    await acceptFriend(db, 'marc', r.id);
    expect(await lists('lea')).toEqual({ in: [], out: [], friends: ['marc'] });
    expect(await lists('marc')).toEqual({ in: [], out: [], friends: ['lea'] });
    expect(await pendingRequests(db, 'marc')).toBe(0);
    expect((await requestFriend(db, 'lea', 'marc')).friends).toBe(true); // redemander un ami ne crée rien
    expect(await db.select().from(s.friendships)).toHaveLength(1);
  });

  it('refus : la demande disparaît chez celui qui refuse, reste « en attente » chez son auteur, exactement comme vers un pseudo inconnu', async () => {
    const a = (await requestFriend(db, 'lea', 'marc')).id;
    const ghost = (await requestFriend(db, 'lea', 'personne')).id;
    const seenByLea = async () => [await lists('lea'), await friendState(db, 'lea', 'marc'), (await exportAccount(db, 'lea'))!.friendRequestsSent.map((r) => r.handle), await (await post({ action: 'request', handle: 'marc' }, lea)).json()];
    const before = await seenByLea();
    expect(await dropFriend(db, 'marc', a)).toBe('refusee');
    expect(await seenByLea()).toEqual(before); // liste, page membre, export, nouvelle demande : rien n'a bougé pour Léa
    expect(new Set((await lists('lea')).out)).toEqual(new Set(['marc', 'personne']));
    // Pour Marc, elle n'existe plus : ni liste, ni signal, ni export, ni acceptation tardive, ni second refus.
    expect(await lists('marc')).toEqual({ in: [], out: [], friends: [] });
    expect(await pendingRequests(db, 'marc')).toBe(0);
    expect(await friendState(db, 'marc', 'lea')).toEqual({ kind: 'none' });
    expect((await exportAccount(db, 'marc'))!.friendRequestsReceived).toEqual([]);
    await expect(acceptFriend(db, 'marc', a)).rejects.toMatchObject({ code: 'introuvable' });
    await expect(dropFriend(db, 'marc', a)).rejects.toMatchObject({ code: 'introuvable' });
    // Léa annule l'une comme l'autre de la même façon ; une demande refaite ensuite arrive de nouveau.
    expect([await dropFriend(db, 'lea', a), await dropFriend(db, 'lea', ghost)]).toEqual(['annulee', 'annulee']);
    await requestFriend(db, 'lea', 'marc');
    expect(await lists('marc')).toEqual({ in: ['lea'], out: [], friends: [] });
  });

  it('refusée, puis celui qui a refusé demande à son tour : les deux deviennent amis', async () => {
    const a = (await requestFriend(db, 'lea', 'marc')).id;
    await dropFriend(db, 'marc', a);
    expect(await requestFriend(db, 'marc', 'lea')).toEqual({ id: a, friends: true });
    expect(await lists('lea')).toEqual({ in: [], out: [], friends: ['marc'] });
    expect(await lists('marc')).toEqual({ in: [], out: [], friends: ['lea'] });
  });

  it('annulation, retrait : la ligne disparaît, un tiers ne peut rien', async () => {
    const b = (await requestFriend(db, 'lea', 'marc')).id;
    await expect(dropFriend(db, 'sam', b)).rejects.toMatchObject({ code: 'introuvable' });
    expect(await dropFriend(db, 'lea', b)).toBe('annulee');
    expect(await pendingRequests(db, 'marc')).toBe(0);
    const c = await befriend('marc');
    await expect(dropFriend(db, 'sam', c)).rejects.toMatchObject({ code: 'introuvable' });
    expect(await dropFriend(db, 'marc', c)).toBe('retire'); // l'un ou l'autre peut retirer
    expect(await lists('lea')).toEqual({ in: [], out: [], friends: [] });
    await expect(dropFriend(db, 'lea', c)).rejects.toMatchObject({ code: 'introuvable' });
  });

  it('double demande croisée : les deux deviennent amis, une seule ligne', async () => {
    await requestFriend(db, 'lea', 'marc');
    await requestFriend(db, 'lea', 'marc'); // deux fois la même : une seule demande
    expect(await db.select().from(s.friendships)).toHaveLength(1);
    expect((await requestFriend(db, 'marc', 'lea')).friends).toBe(true);
    expect(await db.select().from(s.friendships)).toHaveLength(1);
    expect(await lists('marc')).toEqual({ in: [], out: [], friends: ['lea'] });
  });

  it('pseudo exact seulement, jamais soi-même, jamais sans pseudo', async () => {
    await expect(requestFriend(db, 'lea', 'ma')).rejects.toMatchObject({ code: 'pseudo' });
    await expect(requestFriend(db, 'lea', 'marc@example.com')).rejects.toMatchObject({ code: 'pseudo' }); // pas d'adresse e-mail
    await expect(requestFriend(db, 'lea', 'lea')).rejects.toMatchObject({ code: 'toi' });
    await db.update(s.user).set({ handle: null }).where(eq(s.user.id, 'sam'));
    await expect(requestFriend(db, 'sam', 'lea')).rejects.toMatchObject({ code: 'sans-pseudo' });
    await requestFriend(db, 'lea', 'mar'); // un début de pseudo ne trouve personne
    expect(await pendingRequests(db, 'marc')).toBe(0);
    expect(await db.select().from(s.friendships)).toEqual([expect.objectContaining({ toHandle: 'mar', toId: null })]);
  });

  it('pseudo inconnu : même réponse et même liste « envoyées » que pour un pseudo qui existe', async () => {
    const known = await (await post({ action: 'request', handle: 'marc' }, lea)).json() as Record<string, unknown>;
    const unknown = await (await post({ action: 'request', handle: 'personne' }, lea)).json() as Record<string, unknown>;
    expect({ ...known, id: 0 }).toEqual({ ...unknown, id: 0 });
    expect(known).toEqual({ ok: 'envoyee', id: expect.any(String) });
    expect((await listFriends(db, 'lea')).outgoing.map((r) => Object.keys(r).sort().join() + ':' + r.handle).sort()).toEqual(['handle,id:marc', 'handle,id:personne']);
    // Sans JS : même redirection, sans pseudo dans l'URL.
    const res = await post({ action: 'request', handle: 'fantome' }, lea, false);
    expect(res.status).toBe(303);
    expect(res.headers.get('location')).toMatch(/^\/fr\/profil\/amis\/\?ami=envoyee&id=[0-9A-Z]{26}$/);
  });

  it(`limite : ${PENDING_MAX} demandes en attente au plus, que les pseudos existent ou non`, async () => {
    for (let i = 0; i < PENDING_MAX; i++) await requestFriend(db, 'lea', `inconnu-${i}`);
    await expect(requestFriend(db, 'lea', 'marc')).rejects.toMatchObject({ code: 'limite' });
    await expect(requestFriend(db, 'lea', 'inconnu-99')).rejects.toMatchObject({ code: 'limite' });
    expect((await post({ action: 'request', handle: 'marc' }, lea)).status).toBe(422);
    // Accepter la demande de quelqu'un d'autre reste possible, et annuler une demande libère une place.
    expect((await requestFriend(db, 'sam', 'lea')).friends).toBe(false);
    expect((await requestFriend(db, 'lea', 'sam')).friends).toBe(true);
    await dropFriend(db, 'lea', (await listFriends(db, 'lea')).outgoing[0].id);
    expect((await requestFriend(db, 'lea', 'marc')).friends).toBe(false);
  });
});

describe('blocage', () => {
  it('bloquer un ami défait l’amitié ; sa nouvelle demande reste « en attente » chez lui et n’arrive jamais', async () => {
    await befriend('marc');
    await stamp(db, 'marc', 1);
    const review = (await upsertReview(db, 'marc', { cafeId: 'k1', body: 'Très bon filtre.' })).review.id;
    await blockAuthor(db, 'lea', review);
    expect(await lists('lea')).toEqual({ in: [], out: [], friends: [] });
    expect(await lists('marc')).toEqual({ in: [], out: [], friends: [] }); // comme un simple retrait : rien ne dit « bloqué »
    // Marc redemande : pour lui, tout se passe comme d'habitude.
    const again = await (await post({ action: 'request', handle: 'lea' }, marc)).json();
    expect(again).toEqual({ ok: 'envoyee', id: expect.any(String) });
    expect(await lists('marc')).toEqual({ in: [], out: ['lea'], friends: [] });
    expect(await friendState(db, 'marc', 'lea')).toMatchObject({ kind: 'out' });
    // Léa ne voit rien, ne peut pas l'accepter, et son signal reste éteint.
    expect(await lists('lea')).toEqual({ in: [], out: [], friends: [] });
    expect(await pendingRequests(db, 'lea')).toBe(0);
    await expect(acceptFriend(db, 'lea', (again as { id: string }).id)).rejects.toMatchObject({ code: 'introuvable' });
    expect(await friendState(db, 'lea', 'marc')).toEqual({ kind: 'blocked' });
    expect((await exportAccount(db, 'lea'))!.friendRequestsReceived).toEqual([]);
  });

  it('dans l’autre sens : demander à quelqu’un que l’on a bloqué ne lui arrive pas', async () => {
    await stamp(db, 'marc', 1);
    await blockAuthor(db, 'lea', (await upsertReview(db, 'marc', { cafeId: 'k1', body: 'Très bon filtre.' })).review.id);
    expect((await requestFriend(db, 'lea', 'marc')).friends).toBe(false);
    expect(await lists('marc')).toEqual({ in: [], out: [], friends: [] });
    expect(await pendingRequests(db, 'marc')).toBe(0);
    expect(await db.select().from(s.friendships)).toEqual([expect.objectContaining({ fromId: 'lea', toHandle: 'marc', toId: null })]);
    // Une demande croisée ne fait pas des amis par-dessus un blocage.
    expect((await requestFriend(db, 'marc', 'lea')).friends).toBe(false);
    expect(await lists('lea')).toEqual({ in: [], out: ['marc'], friends: [] });
    expect((await listFriends(db, 'marc')).friends).toEqual([]);
  });

  it('bloquer l’auteur d’une demande reçue : elle disparaît chez qui bloque, reste « en attente » chez son auteur, les suivantes n’arrivent plus', async () => {
    const id = (await requestFriend(db, 'marc', 'lea')).id;
    await expect(blockRequester(db, 'sam', id)).rejects.toMatchObject({ code: 'introuvable' }); // seulement son destinataire
    await expect(blockRequester(db, 'marc', id)).rejects.toMatchObject({ code: 'introuvable' });
    await blockRequester(db, 'lea', id);
    expect(await db.select().from(s.userBlocks)).toEqual([expect.objectContaining({ blockerId: 'lea', blockedId: 'marc' })]);
    expect(await lists('lea')).toEqual({ in: [], out: [], friends: [] });
    expect(await lists('marc')).toEqual({ in: [], out: ['lea'], friends: [] });
    expect(await friendState(db, 'marc', 'lea')).toEqual({ kind: 'out', id });
    expect(await requestFriend(db, 'marc', 'lea')).toEqual({ id, friends: false }); // redemander ne change rien, pour lui comme pour elle
    expect(await pendingRequests(db, 'lea')).toBe(0);
    await expect(blockRequester(db, 'lea', id)).rejects.toMatchObject({ code: 'introuvable' });
    // Débloqué, la demande qu'elle a écartée ne revient pas ; annulée puis refaite, elle arrive comme celle d'un autre membre.
    await unblockMember(db, 'lea', 'marc');
    expect(await lists('lea')).toEqual({ in: [], out: [], friends: [] });
    await dropFriend(db, 'marc', id);
    await requestFriend(db, 'marc', 'lea');
    expect(await lists('lea')).toEqual({ in: ['marc'], out: [], friends: [] });
  });

  it('bloquer l’auteur d’un avis qui avait une demande en cours : sa demande reste « en attente » chez lui', async () => {
    await stamp(db, 'marc', 1);
    const review = (await upsertReview(db, 'marc', { cafeId: 'k1', body: 'Très bon filtre.' })).review.id;
    const id = (await requestFriend(db, 'marc', 'lea')).id;
    const mine = (await requestFriend(db, 'lea', 'sam')).id; // sans rapport : ne bouge pas
    await blockAuthor(db, 'lea', review);
    expect(await lists('marc')).toEqual({ in: [], out: ['lea'], friends: [] });
    expect(await friendState(db, 'marc', 'lea')).toEqual({ kind: 'out', id });
    expect(await lists('lea')).toEqual({ in: [], out: ['sam'], friends: [] });
    expect((await db.select().from(s.friendships)).map((r) => r.id).sort()).toEqual([id, mine].sort());
  });
});

describe('ce que voient deux amis', () => {
  it('les cafés tamponnés de l’autre, à la semaine près ; jamais une visite déclarée, une note ou une heure', async () => {
    await befriend('marc');
    await stamp(db, 'marc', 1);
    await addVisit(db, 'marc', { cafeId: 'k2', visitedOn: today, notePrivate: 'note secrète' }); // déclarée : pas un tampon
    const [f] = (await listFriends(db, 'lea')).friends;
    expect(f).toEqual({ id: expect.any(String), handle: 'marc', linked: false, hides: false, cafes: 1, last: [{ name: 'Café 1', href: '/belgique/liege/cafe-1/', week: 'cette semaine' }] });
    expect(JSON.stringify(await listFriends(db, 'lea'))).not.toMatch(/note secrète|Café 2|\d{4}-\d{2}-\d{2}|\d{10}/); // ni note, ni café déclaré, ni date, ni horodatage
    expect(await friendsAt(db, 'lea', 'k1')).toEqual(['marc']);
    expect(await friendsAt(db, 'lea', 'k2')).toEqual([]);
    expect(await friendsAt(db, 'marc', 'k1')).toEqual([]); // Léa n'y a pas de tampon
  });

  it('un non-ami ne voit rien : ni demande en attente, ni refus, ni ancien ami', async () => {
    await stamp(db, 'marc', 1);
    const id = (await requestFriend(db, 'lea', 'marc')).id;
    const nothing = async () => {
      expect((await listFriends(db, 'lea')).friends).toEqual([]);
      expect(await friendsAt(db, 'lea', 'k1')).toEqual([]);
      expect(await friendBoard(db, 'lea')).toEqual([]);
      expect(await friendsAt(db, 'sam', 'k1')).toEqual([]);
    };
    await nothing(); // demande en attente
    await acceptFriend(db, 'marc', id);
    expect(await friendsAt(db, 'lea', 'k1')).toEqual(['marc']);
    await dropFriend(db, 'marc', id);
    await nothing(); // amitié retirée
  });

  it('« cacher mes passages » : plus rien pour ses amis ni pour lui (réciproque), l’amitié reste', async () => {
    await befriend('marc');
    await stamp(db, 'marc', 1);
    await stamp(db, 'lea', 2);
    await db.update(s.user).set({ friendsHideVisits: true }).where(eq(s.user.id, 'marc'));
    const [f] = (await listFriends(db, 'lea')).friends;
    expect(f).toMatchObject({ handle: 'marc', hides: true, cafes: 0, last: [] });
    expect(await friendsAt(db, 'lea', 'k1')).toEqual([]);
    expect((await friendBoard(db, 'lea')).map((r) => r.handle)).toEqual(['lea']);
    // Réciproque : celui qui cache ne voit plus rien de ses amis non plus, et tout revient quand il rallume.
    expect((await listFriends(db, 'marc')).friends[0]).toMatchObject({ handle: 'lea', hides: true, cafes: 0, last: [] });
    expect(await friendsAt(db, 'marc', 'k2')).toEqual([]);
    expect((await friendBoard(db, 'marc')).map((r) => r.handle)).toEqual(['marc']);
    await db.update(s.user).set({ friendsHideVisits: false }).where(eq(s.user.id, 'marc'));
    expect(await friendsAt(db, 'marc', 'k2')).toEqual(['lea']);
  });

  it('classement du mois entre amis : le calcul de « Ce mois-ci », entre amis seulement, même sans participer au classement public', async () => {
    await befriend('marc');
    await befriend('sam');
    for (const i of [1, 2]) await stamp(db, 'marc', i);
    await stamp(db, 'lea', 1);
    await stamp(db, 'nina', 3); // pas une amie
    await db.insert(s.visits).values({ id: 'old', userId: 'sam', cafeId: 'k1', visitedOn: '2020-01-15', confirmation: 'confirmed', createdAt: new Date('2020-01-15') }); // un autre mois
    expect((await friendBoard(db, 'lea')).map(({ rank, handle, cafes }) => [rank, handle, cafes])).toEqual([[1, 'marc', 2], [2, 'lea', 1]]);
    expect(await leaderboard(db, { since: monthStart() })).toEqual([]); // personne ne participe au classement public : il reste vide
    expect((await friendBoard(db, 'nina')).map((r) => r.handle)).toEqual(['nina']);
  });

  it('fiche café : « Léa et 2 amis ont un tampon ici », sans date', () => {
    expect(friendsHereLine([])).toBeNull();
    expect(friendsHereLine(['lea'])).toBe('lea a un tampon ici.');
    expect(friendsHereLine(['lea', 'marc'])).toBe('lea et 1 ami ont un tampon ici.');
    expect(friendsHereLine(['lea', 'marc', 'sam'])).toBe('lea et 2 amis ont un tampon ici.');
    expect(friendsHereLine([null])).toBe('Un ami a un tampon ici.');
  });

  it('semaine d’un tampon : jamais plus précis', () => {
    const now = new Date('2026-12-23T10:00:00Z'); // mercredi
    expect(weekLabel(+new Date('2026-12-21T07:00:00Z'), now)).toBe('cette semaine');
    expect(weekLabel(+new Date('2026-12-20T22:00:00Z'), now)).toBe('la semaine dernière'); // dimanche 23 h à Bruxelles
    expect(weekLabel(+new Date('2026-12-02T10:00:00Z'), now)).toBe('semaine du 30 novembre');
    expect(weekLabel(+new Date('2025-06-04T10:00:00Z'), now)).toBe('semaine du 2 juin 2025');
  });

  it('ticket : « premier de tes amis à tamponner ici », seulement quand c’est vrai', async () => {
    const LINE = 'Tu es le premier de tes amis à tamponner ici.';
    const ticket = async (userId: string, i: number, confirmed = true) => {
      const from = new Date();
      await addVisit(db, userId, { cafeId: `k${i}`, visitedOn: today, position: confirmed ? at(i) : null });
      return (await visitTicket(db, userId, `k${i}`, from, new Date(), 'fr')).context;
    };
    expect(await ticket('lea', 1)).not.toContain(LINE); // sans ami : la phrase ne voudrait rien dire
    await befriend('marc');
    expect(await ticket('lea', 2)).toContain(LINE);
    expect(await ticket('lea', 3, false)).not.toContain(LINE); // visite déclarée : pas un tampon
    expect(await ticket('marc', 2)).not.toContain(LINE); // Léa y a déjà son tampon
    expect(await firstAmongFriends(db, 'lea', 'k2', new Date(0), new Date(1))).toBe(false); // un ancien tampon ne la fait pas revenir
    await db.update(s.user).set({ friendsHideVisits: true }).where(eq(s.user.id, 'marc'));
    expect(await ticket('lea', 4)).not.toContain(LINE); // son seul ami cache ses passages : rien à comparer
  });
});

describe('routes', () => {
  it('session exigée ; chaque action vérifie que la ligne est bien celle du membre', async () => {
    await expect(post({ action: 'request', handle: 'marc' }, null)).rejects.toMatchObject({ response: { status: 401 } });
    const { id } = await (await post({ action: 'request', handle: 'marc' }, lea)).json() as { id: string };
    const sam = await seedUser(db, 'sam');
    for (const action of ['accept', 'drop', 'block']) expect((await post({ action, id }, sam)).status).toBe(404);
    expect((await post({ action: 'accept', id }, lea)).status).toBe(404);
    expect((await post({ action: 'block', id }, lea)).status).toBe(404);
    expect((await post({ action: 'nope', id }, lea)).status).toBe(400);
    expect(await (await post({ action: 'accept', id }, marc)).json()).toEqual({ ok: 'amis', id });
    const res = await post({ action: 'drop', id, next: 'https://ailleurs.example/' }, marc, false);
    expect([res.status, res.headers.get('location')]).toEqual([303, '/fr/profil/amis/?ami=retire']); // chemin interne seulement
    expect(await db.select().from(s.friendships)).toEqual([]);
  });
});

describe('compte', () => {
  it('export : amis, demandes envoyées et reçues, réglage ; rien de l’autre membre que son pseudo', async () => {
    await befriend('marc');
    await requestFriend(db, 'lea', 'personne');
    await requestFriend(db, 'sam', 'lea');
    const data = (await exportAccount(db, 'lea'))!;
    expect(data.profile).toMatchObject({ friendsHideVisits: false });
    expect(data.friends).toEqual([{ handle: 'marc', since: expect.any(String) }]);
    expect(data.friendRequestsSent).toEqual([{ handle: 'personne', createdAt: expect.any(String) }]);
    expect(data.friendRequestsReceived).toEqual([{ handle: 'sam', createdAt: expect.any(String) }]);
    expect(JSON.stringify([data.friends, data.friendRequestsSent, data.friendRequestsReceived])).not.toMatch(/example\.com|"(id|toId|fromId)"/);
  });

  it('suppression du compte : ses amitiés et ses demandes partent avec lui, des deux côtés', async () => {
    await befriend('marc');
    await requestFriend(db, 'lea', 'sam');
    await requestFriend(db, 'nina', 'lea');
    await befriend('sam', 'marc'); // une amitié entre deux autres membres ne bouge pas
    await deleteAccount(db, env.MEDIA, 'lea');
    expect(await db.select({ from: s.friendships.fromId, to: s.friendships.toId }).from(s.friendships)).toEqual([{ from: 'marc', to: 'sam' }]);
    expect(await lists('marc')).toEqual({ in: [], out: [], friends: ['sam'] });
    expect(await lists('nina')).toEqual({ in: [], out: [], friends: [] });
  });
});
