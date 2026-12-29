import { env } from 'cloudflare:workers';
import { beforeEach, describe, expect, it } from 'vitest';
import { and, eq, gte } from 'drizzle-orm';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { evaluateBadges, FIRST_STAMP_BADGES, FIRST_STAMP_WOFFEES } from '../../src/domain/badges';
import { addPastVisits, addVisit, deleteVisit } from '../../src/domain/collection';
import { hasRanked, leaderboard, monthStart, ProfileError, publicProfile, rankOf, updateProfile, validateHandle } from '../../src/domain/leaderboard';
import { anonVoter, toggleLike } from '../../src/domain/likes';
import { activeOffers, myRedemptions, redeem, ShopError, validateCode } from '../../src/domain/shop';
import { activeBonsOf } from '../../src/lib/offers';
import { loadQuest } from '../../src/domain/quests';
import { addDays, isoWeek, todayInBrussels } from '../../src/domain/secret-stickers';
import { loadStreak } from '../../src/domain/streak';
import { type Ticket, TICKET_WINDOW_MS, visitTicket } from '../../src/domain/ticket';
import { balance, WOFFEE_RULES } from '../../src/domain/woffees';
import { GET as getLikes, POST as postLike } from '../../src/pages/api/likes';
import { POST as postProfile } from '../../src/pages/api/profile';
import { POST as postVisit } from '../../src/pages/api/visits';
import { POST as deleteVisitRoute } from '../../src/pages/api/visits/[id]/delete';
import { appliquer, createOffer, OpsError } from '../../scripts/ops/ops';
import { apiCtx, LIEGE, NOW, seedUser, seedWorld } from '../helpers/fixtures';

const at = (i: number) => ({ lat: LIEGE.lat + i * 0.001, lon: LIEGE.lon, accuracy: 10 }); // sur place au café k{i}
const R = WOFFEE_RULES;

let db: Db;
beforeEach(async () => {
  db = await seedWorld(6);
  // Le stockage D1 est partagé entre les tests du fichier : on repart de zéro (cascade sur visites, journal, échanges…).
  await db.batch([db.delete(s.user), db.delete(s.cafeLikes), db.delete(s.offers)]);
  for (const id of ['u1', 'u2', 'u3']) await seedUser(db, id);
});

/** Visite par l'API, en JSON ; `i` place le membre au comptoir du café k{i} (NaN : sans position, donc déclarée). */
const post = async (cafeId: string, visitedOn: string, i: number, userId = 'u1') => {
  const fd = new FormData();
  for (const [k, v] of Object.entries({ cafeId, visitedOn, ...at(i) })) fd.set(k, String(v));
  const res = await postVisit(apiCtx(new Request('https://wheres.coffee/api/visits/', { method: 'POST', body: fd, headers: { accept: 'application/json' } }), await seedUser(db, userId)));
  return await res.json() as { woffees: number; confirmed: boolean; ticket: Ticket & { status: string } };
};
const confirmedOn = (userId: string, cafeId: string, visitedOn: string, confirmation: 'confirmed' | 'declared' = 'confirmed') =>
  db.insert(s.visits).values({ id: `${userId}-${cafeId}-${visitedOn}`, userId, cafeId, visitedOn, confirmation, createdAt: NOW });
/** Écritures du journal du membre depuis `since`, hors Couronne du comptoir (elle n'est pas sur le ticket). */
const written = async (userId: string, since: Date) =>
  (await db.select().from(s.woffeeLedger).where(and(eq(s.woffeeLedger.userId, userId), gte(s.woffeeLedger.createdAt, since)))).filter((r) => r.reason !== 'crown');
const amounts = (xs: { amount: number }[]) => xs.map((x) => x.amount).sort((a, b) => a - b);

describe('woffees des visites', () => {
  it('première visite confirmée +30, autre jour +10, déclarée +5', async () => {
    expect((await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01', position: at(1) })).woffees).toBe(R.firstConfirmedVisit);
    expect((await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-02', position: at(1) })).woffees).toBe(R.repeatConfirmedVisit);
    expect((await addVisit(db, 'u1', { cafeId: 'k2', visitedOn: '2026-12-02' })).woffees).toBe(R.declaredVisit);
    expect(await balance(db, 'u1')).toBe(45);
  });

  it('premier tampon confirmé : la visite et ses deux stickers font le chiffre annoncé sur l’accueil', async () => {
    await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01', position: at(1) });
    expect((await evaluateBadges(db, 'u1')).newly).toEqual(expect.arrayContaining([...FIRST_STAMP_BADGES]));
    expect(await balance(db, 'u1')).toBe(FIRST_STAMP_WOFFEES);
  });

  it('pas de double gain le même jour ; une déclarée confirmée ensuite reçoit la différence', async () => {
    await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01' });
    expect((await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01' })).woffees).toBe(0);
    expect((await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01', position: at(1) })).woffees).toBe(25);
    expect((await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01', position: at(1) })).woffees).toBe(0);
    expect(await balance(db, 'u1')).toBe(R.firstConfirmedVisit);
    expect(await db.select().from(s.visits)).toHaveLength(1);
  });

  it('deux enregistrements simultanés le même jour : une seule visite, un seul gain', async () => {
    await Promise.all([1, 2, 3].map(() => addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01' })));
    expect(await db.select().from(s.visits)).toHaveLength(1);
    expect(await balance(db, 'u1')).toBe(R.declaredVisit);
  });

  it('une visite notée ne rapporte qu’une fois par café, même à d’autres dates ou envoyée en rafale', async () => {
    const days = Array.from({ length: 10 }, (_, i) => `2010-01-${10 + i}`);
    const all = await Promise.all(days.map((visitedOn) => addVisit(db, 'u1', { cafeId: 'k1', visitedOn })));
    expect(await db.select().from(s.visits)).toHaveLength(10); // toutes au passeport
    expect(await balance(db, 'u1')).toBe(R.declaredVisit);
    // La visite payée supprimée : ses woffees partent, la suivante peut de nouveau rapporter, jamais deux.
    await deleteVisit(db, 'u1', all.find((v) => v.woffees)!.id);
    expect(await balance(db, 'u1')).toBe(0);
    for (const visitedOn of ['2011-01-01', '2011-01-02']) await addVisit(db, 'u1', { cafeId: 'k1', visitedOn });
    expect(await balance(db, 'u1')).toBe(R.declaredVisit);
    // Un vrai passage garde son plein tarif.
    expect((await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01', position: at(1) })).woffees).toBe(R.firstConfirmedVisit);
  });

  it('la suppression d’une visite annule ses woffees par une écriture inverse', async () => {
    const v = await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01', position: at(1) });
    await deleteVisit(db, 'u1', v.id);
    expect(await balance(db, 'u1')).toBe(0);
    const rows = await db.select().from(s.woffeeLedger).where(eq(s.woffeeLedger.ref, v.id));
    expect(rows.map((r) => [r.reason, r.amount])).toEqual([['visit', 30], ['visit_reversal', -30]]);
  });

  it('un badge rapporte +50 une seule fois', async () => {
    await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01' });
    expect((await evaluateBadges(db, 'u1')).woffees).toBe(R.badge); // first-sip
    expect((await evaluateBadges(db, 'u1')).woffees).toBe(0);
    expect(await balance(db, 'u1')).toBe(R.declaredVisit + R.badge);
  });

  it('API : la réponse dit les woffees gagnés et si la visite compte au classement ; suppression par la route', async () => {
    const fd = new FormData();
    fd.set('cafeId', 'k1');
    fd.set('visitedOn', '2026-12-01');
    const user = await seedUser(db, 'u1');
    const res = await postVisit(apiCtx(new Request('https://wheres.coffee/api/visits/', { method: 'POST', body: fd, headers: { accept: 'application/json' } }), user));
    const body = await res.json() as { woffees: number; confirmed: boolean; visit: { id: string } };
    expect(body).toMatchObject({ woffees: R.declaredVisit + R.badge, confirmed: false });
    // De quoi coller les stickers sans relire le passeport : exactement les nouveaux, nommés et dessinés.
    const gained = body as unknown as { newBadges: string[]; stickers: { id: string; name: string; art: string | null }[] };
    expect(gained.newBadges).toContain('first-sip');
    expect(gained.stickers.map((x) => x.id)).toEqual(gained.newBadges);
    expect(gained.stickers.every((x) => x.name && /\.png$/.test(x.art ?? ''))).toBe(true);
    // « Et maintenant ? » : l'objectif le plus proche, calculé après la visite (1/5 du palier Bronze), avec les cafés qui comptent.
    expect(body).toMatchObject({ ticket: { status: 'declared', next: { text: 'Plus que 4 cafés à Liège pour décrocher le sticker Bronze\u00a0!', href: '/fr/belgique/liege/?nonvisites=1#toutes', cta: 'Voir les cafés qui comptent' } } });

    const del = (u: unknown) => deleteVisitRoute(apiCtx(new Request(`https://wheres.coffee/api/visits/${body.visit.id}/delete/`, { method: 'POST', headers: { accept: 'application/json' } }), u, { id: body.visit.id }));
    expect((await del(await seedUser(db, 'u2'))).status).toBe(404); // pas la sienne
    expect(await (await del(user)).json()).toEqual({ balance: R.badge }); // le badge reste acquis
  });
});

describe('série de semaines', () => {
  const streakRows = async () => (await db.select().from(s.woffeeLedger).where(eq(s.woffeeLedger.reason, 'streak'))).map((r) => [r.userId, r.ref, r.amount]);

  it('prime de palier : rien à la lecture, versée une seule fois, même si la série est perdue puis refaite', async () => {
    for (const d of ['2026-11-24', '2026-12-01', '2026-12-08', '2026-12-15']) await confirmedOn('u1', 'k1', d); // NOW : dimanche 20/12
    expect(await loadStreak(db, 'u1', NOW)).toMatchObject({ current: 4, thisWeek: 1, woffees: 0 });
    expect(await balance(db, 'u1')).toBe(0);
    expect((await loadStreak(db, 'u1', NOW, { award: true })).woffees).toBe(R.streak);
    expect((await loadStreak(db, 'u1', NOW, { award: true })).woffees).toBe(0);
    // Deux semaines vides (un seul joker), puis quatre nouvelles semaines : palier 4 atteint une seconde fois, déjà payé.
    for (const d of ['2027-01-05', '2027-01-12', '2027-01-19', '2027-01-26']) await confirmedOn('u1', 'k1', d);
    expect(await loadStreak(db, 'u1', new Date('2027-01-27T12:00:00Z'), { award: true })).toMatchObject({ current: 4, best: 4, woffees: 0 });
    expect(await streakRows()).toEqual([['u1', 'streak:4', R.streak]]);
    expect(await balance(db, 'u1')).toBe(R.streak);
  });

  it('8 semaines d’un coup : les deux paliers atteints sont versés, pas le troisième', async () => {
    for (let i = 0; i < 8; i++) await confirmedOn('u1', 'k1', addDays('2026-12-15', -7 * i));
    expect((await loadStreak(db, 'u1', NOW, { award: true })).woffees).toBe(2 * R.streak);
    expect((await streakRows()).map((r) => r[1])).toEqual(['streak:4', 'streak:8']);
  });

  it('seules les visites confirmées comptent : déclarées et souvenirs ne valident aucune semaine', async () => {
    for (const d of ['2026-11-24', '2026-12-01', '2026-12-08', '2026-12-15']) await confirmedOn('u1', 'k1', d, 'declared');
    await addPastVisits(db, 'u1', [{ cafeId: 'k2', visitedOn: '2026-12-16' }], NOW);
    expect(await loadStreak(db, 'u1', NOW, { award: true })).toMatchObject({ current: 0, best: 0, thisWeek: 0, woffees: 0 });
  });

  it('API : la première visite confirmée de la semaine valide la semaine et verse le palier ; une date choisie ne fabrique pas de semaine', async () => {
    const today = todayInBrussels();
    for (const i of [1, 2, 3]) await confirmedOn('u1', 'k2', addDays(today, -7 * i));
    // Visite déclarée (sans position) : ni ligne ni prime.
    const prime = { label: 'Série de 4 semaines', amount: R.streak };
    const declared = await post('k3', today, NaN);
    expect(declared).toMatchObject({ confirmed: false, ticket: { week: [] } });
    expect(declared.ticket.lines).not.toContainEqual(prime);
    const first = await post('k1', today, 1);
    expect(first).toMatchObject({ confirmed: true, ticket: { week: expect.arrayContaining(['Série de 4 semaines\u00a0: semaine validée.']) } }); // la quête tirée cette semaine peut se réussir avec la même visite
    expect(first.ticket.lines).toContainEqual(prime);
    // Sur place avec des dates anciennes : de simples visites notées, sans effet sur la série.
    for (const i of [4, 5, 6, 7]) expect((await post('k4', addDays(today, -7 * i), 4)).ticket.lines).not.toContainEqual(prime);
    expect(await loadStreak(db, 'u1')).toMatchObject({ current: 4, thisWeek: 1 });
    expect(await streakRows()).toEqual([['u1', 'streak:4', R.streak]]);
  });
});

describe('quête de la semaine', () => {
  const questRows = async () => (await db.select().from(s.woffeeLedger).where(eq(s.woffeeLedger.reason, 'quest'))).map((r) => [r.userId, r.ref, r.amount]);
  const line = { label: 'Quête de la semaine', amount: R.quest };

  it('passeport vide : un café jamais visité ; prime versée une seule fois par semaine, sur une visite confirmée', async () => {
    const today = todayInBrussels(), ref = `quest:${isoWeek(today)}`;
    expect(await loadQuest(db, 'u1')).toMatchObject({ label: 'Tamponne un café où tu n’es jamais allé.', done: false, woffees: 0 });
    // Déclarée : la quête attend. Lecture seule (passeport) : rien ne se verse.
    expect((await post('k1', today, NaN)).ticket).toMatchObject({ week: [], quest: { label: 'Tamponne un café où tu n’es jamais allé.' } });
    expect(await loadQuest(db, 'u1')).toMatchObject({ done: false, woffees: 0 });
    // La même visite confirmée sur place : quête réussie, prime comptée dans les woffees de la réponse.
    const before = await balance(db, 'u1');
    const ok = await post('k1', today, 1);
    expect(ok.ticket.lines).toContainEqual(line);
    expect(ok.ticket).toMatchObject({ quest: null, week: expect.arrayContaining(['Quête de la semaine réussie.']) });
    expect(await balance(db, 'u1') - before).toBe(ok.woffees);
    // Un second café confirmé la même semaine : plus de prime, la quête reste la même et reste réussie.
    expect((await post('k2', today, 2)).ticket.lines).not.toContainEqual(line);
    expect(await loadQuest(db, 'u1', new Date(), { award: true })).toMatchObject({ label: 'Tamponne un café où tu n’es jamais allé.', done: true, woffees: 0 });
    expect(await questRows()).toEqual([['u1', ref, R.quest]]);
    // Supprimer la visite ne reprend pas la prime et ne la reverse pas une seconde fois.
    const [v] = await db.select().from(s.visits).where(eq(s.visits.cafeId, 'k1'));
    await deleteVisit(db, 'u1', v.id);
    await post('k3', today, 3);
    expect(await questRows()).toEqual([['u1', ref, R.quest]]);
  });

  it('semaine suivante : nouvelle clé, la prime peut retomber ; chaque membre a la sienne', async () => {
    const now = new Date('2026-12-23T12:00:00Z'), next = new Date('2026-12-30T12:00:00Z');
    const confirmed = (userId: string, cafeId: string, at: Date) => db.insert(s.visits)
      .values({ id: `${userId}-${cafeId}-${+at}`, userId, cafeId, visitedOn: at.toISOString().slice(0, 10), confirmation: 'confirmed', createdAt: at, confirmedAt: at });
    await confirmed('u1', 'k1', now);
    await confirmed('u2', 'k1', now);
    expect((await loadQuest(db, 'u1', now, { award: true }))!.woffees).toBe(R.quest);
    expect((await loadQuest(db, 'u2', now, { award: true }))!.woffees).toBe(R.quest);
    // S53 : k1 est désormais au passeport ; une visite de la semaine passée ne réussit pas la quête de celle-ci.
    expect(await loadQuest(db, 'u1', next, { award: true })).toMatchObject({ done: false, woffees: 0 });
    for (let i = 1; i <= 6; i++) await confirmed('u1', `k${i}`, next); // de quoi réussir n'importe quel gabarit : un retour et des nouveaux
    expect((await loadQuest(db, 'u1', next, { award: true }))!.woffees).toBe(R.quest);
    expect((await loadQuest(db, 'u1', next, { award: true }))!.woffees).toBe(0);
    expect((await questRows()).sort()).toEqual([['u1', 'quest:2026-W52', R.quest], ['u1', 'quest:2026-W53', R.quest], ['u2', 'quest:2026-W52', R.quest]]);
  });
});

describe('ticket de tampon', () => {
  it('premier café d’une ville : la ville entre dans le passeport', async () => {
    expect((await post('k1', todayInBrussels(), 1)).ticket).toMatchObject({ context: ['Liège entre dans ton passeport.'] });
  });
  it('une ligne par écriture du journal de cette visite, total égal à leur somme ; contexte, suite et avis', async () => {
    const today = todayInBrussels();
    for (const i of [1, 2, 3]) await confirmedOn('u1', 'k2', addDays(today, -7 * i)); // de quoi faire tomber un palier de série
    const mark = new Date();
    const r = await post('k1', today, 1);
    const rows = await written('u1', mark);
    expect(amounts(r.ticket.lines)).toEqual(amounts(rows));
    // La quête de la semaine dépend du tirage (retour ou nouveau café) : sa ligne n'est là que si elle vient d'être réussie.
    expect(new Set(r.ticket.lines.map((l) => l.label).filter((l) => l !== 'Quête de la semaine')))
      .toEqual(new Set(['Nouveau café confirmé sur place', 'Série de 4 semaines', 'Sticker First Sip', 'Sticker Premier tampon']));
    expect(r.ticket.total).toBe(rows.reduce((n, x) => n + x.amount, 0));
    // Le solde bouge d'autant, Couronne du comptoir comprise (elle n'a pas de ligne ici).
    const crown = (await db.select().from(s.woffeeLedger).where(and(eq(s.woffeeLedger.userId, 'u1'), eq(s.woffeeLedger.reason, 'crown')))).reduce((n, x) => n + x.amount, 0);
    expect(r.woffees).toBe(r.ticket.total + crown);
    expect(r.ticket).toMatchObject({ status: 'confirmed', context: ['Ton 2e café à Liège.'], review: R.firstReview, next: { cta: 'Voir les cafés qui comptent' } });

    // La même visite renvoyée : rien de neuf au journal, donc aucune ligne et un total nul.
    expect((await post('k1', today, 1)).ticket).toMatchObject({ lines: [], total: 0, context: ['Ton 2e café à Liège.'] });
    // Retour un autre jour, déclaré puis avec une position (qui ne vaut que pour aujourd'hui) : l'état le dit, les lignes restent celles du journal.
    const back = await post('k1', addDays(today, -1), NaN);
    expect(back.ticket).toMatchObject({ status: 'declared', lines: [], total: 0, context: ['Ton 2e passage ici.'] });
    expect((await post('k1', addDays(today, -2), 5)).ticket).toMatchObject({ status: 'past', context: ['Ton 3e passage ici.'] });
    expect((await post('k2', today, 5)).ticket.status).toBe('far');
    // Un avis déjà donné : plus d'invitation.
    await db.insert(s.reviews).values({ id: 'r1', cafeId: 'k1', userId: 'u1', body: 'Bon.', createdAt: NOW, updatedAt: NOW });
    expect((await post('k1', today, 1)).ticket.review).toBeNull();
  });

  it('sans JS : la redirection porte la fenêtre du ticket, et la relecture donne les mêmes lignes que le journal', async () => {
    const fd = new FormData();
    for (const [k, v] of Object.entries({ cafeId: 'k1', visitedOn: todayInBrussels(), next: '/fr/belgique/liege/cafe-1/', ...at(1) })) fd.set(k, String(v));
    const mark = new Date();
    const res = await postVisit(apiCtx(new Request('https://wheres.coffee/api/visits/', { method: 'POST', body: fd }), await seedUser(db, 'u1')));
    expect(res.status).toBe(303);
    const [, from, to] = /^\/fr\/belgique\/liege\/cafe-1\/\?visite=confirmed&ticket=(\d+)-(\d+)-\w+&timbres=[^#]+#ticket$/.exec(res.headers.get('location')!)!;
    expect(+to - +from).toBeLessThanOrEqual(TICKET_WINDOW_MS);
    const ticket = await visitTicket(db, 'u1', 'k1', new Date(+from), new Date(+to), 'fr');
    const rows = await written('u1', mark);
    expect(rows.length).toBeGreaterThan(2);
    expect(amounts(ticket.lines)).toEqual(amounts(rows));
    expect(ticket.total).toBe(rows.reduce((n, x) => n + x.amount, 0));
    // Hors fenêtre : rien n'est repris d'une autre visite.
    expect((await visitTicket(db, 'u1', 'k1', new Date(+to + 1), new Date(+to + 1000), 'fr')).lines).toEqual([]);
  });
});

describe('likes', () => {
  const likeReq = (cafeId: string, cookie?: string) => {
    const fd = new FormData();
    fd.set('cafeId', cafeId);
    return new Request('https://wheres.coffee/api/likes/', { method: 'POST', body: fd, headers: cookie ? { cookie } : {} });
  };

  it('membre : interrupteur sur u:<id>', async () => {
    expect(await toggleLike(db, 'k1', 'u:u1')).toEqual({ liked: true, count: 1 });
    expect(await toggleLike(db, 'k1', 'u:u2')).toEqual({ liked: true, count: 2 });
    expect(await toggleLike(db, 'k1', 'u:u1')).toEqual({ liked: false, count: 1 });
  });

  it('anonyme : cookie posé au premier clic seulement, votant haché et salé, interrupteur', async () => {
    const first = await postLike(apiCtx(likeReq('k1'), null));
    expect(await first.json()).toEqual({ liked: true, count: 1 });
    const cookie = first.headers.get('set-cookie')!;
    expect(cookie).toMatch(/^wc_like=[0-9a-f-]{36}; Max-Age=31536000; Path=\/; HttpOnly; Secure; SameSite=Lax$/);
    const id = cookie.split(';')[0].split('=')[1];
    const [row] = await db.select().from(s.cafeLikes);
    expect(row.voter).toBe(await anonVoter(id, 'test-like-salt'));
    expect(row.voter).not.toContain(id);

    const second = await postLike(apiCtx(likeReq('k1', `wc_like=${id}`), null));
    expect(second.headers.get('set-cookie')).toBeNull();
    expect(await second.json()).toEqual({ liked: false, count: 0 });

    const counts = await getLikes(apiCtx(new Request(`https://wheres.coffee/api/likes/?ids=k1,k2`, { headers: { cookie: `wc_like=${id}` } }), null));
    expect(await counts.json()).toEqual({ counts: { k1: 0, k2: 0 }, liked: [] });
  });

  it('GET des compteurs et des likes du membre ; café inconnu → 404', async () => {
    await toggleLike(db, 'k2', 'u:u1');
    await toggleLike(db, 'k2', 'a:x');
    const res = await getLikes(apiCtx(new Request('https://wheres.coffee/api/likes/?ids=k1,k2'), { id: 'u1' }));
    expect(await res.json()).toEqual({ counts: { k1: 0, k2: 2 }, liked: ['k2'] });
    expect((await postLike(apiCtx(likeReq('nope'), { id: 'u1' }))).status).toBe(404);
  });
});

describe('profil public et classement', () => {
  it('validation du pseudo', async () => {
    expect(validateHandle(' Marie-Liege ')).toBe('marie-liege');
    for (const bad of ['ab', 'a'.repeat(25), 'marie_l', 'élodie', 'admin', 'wheres']) expect(() => validateHandle(bad)).toThrow(ProfileError);
    await updateProfile(db, 'u1', { handle: 'marie' });
    await expect(updateProfile(db, 'u2', { handle: 'Marie' })).rejects.toMatchObject({ status: 409 });
    await expect(updateProfile(db, 'u2', { profilePublic: true })).rejects.toMatchObject({ status: 422 }); // public sans pseudo
  });

  it('formulaire profil : le champ caché « off » précède la case, la dernière valeur gagne', async () => {
    const send = async (...vals: string[]) => {
      const fd = new FormData(); fd.set('handle', 'marie'); fd.set('next', '/fr/profil/');
      for (const v of vals) fd.append('profilePublic', v);
      const res = await postProfile(apiCtx(new Request('https://wheres.coffee/api/profile/', { method: 'POST', body: fd }), { id: 'u1' }));
      expect(res.status).toBe(303);
      return (await db.select({ p: s.user.profilePublic }).from(s.user).where(eq(s.user.id, 'u1')).get())!.p;
    };
    expect(await send('off', 'on')).toBe(true);
    expect(await send('off')).toBe(false);
  });

  it('formulaire profil : la case classement est indépendante de la case profil public', async () => {
    const fd = new FormData(); fd.set('handle', 'marie'); fd.set('next', '/fr/profil/');
    fd.append('profilePublic', 'off'); fd.append('rankingOptIn', 'off'); fd.append('rankingOptIn', 'on');
    const res = await postProfile(apiCtx(new Request('https://wheres.coffee/api/profile/', { method: 'POST', body: fd }), { id: 'u1' }));
    expect(res.status).toBe(303);
    expect(await db.select({ p: s.user.profilePublic, r: s.user.rankingOptIn }).from(s.user).where(eq(s.user.id, 'u1')).get()).toEqual({ p: false, r: true });
  });

  it('publicProfile : null si privé', async () => {
    await updateProfile(db, 'u1', { handle: 'marie' });
    expect(await publicProfile(db, 'marie')).toBeNull();
    await addVisit(db, 'u1', { cafeId: 'k1', visitedOn: '2026-12-01', position: at(1) });
    await addVisit(db, 'u1', { cafeId: 'k2', visitedOn: '2026-12-01' });
    await updateProfile(db, 'u1', { profilePublic: true });
    expect(await publicProfile(db, 'marie')).toMatchObject({ handle: 'marie', confirmedCafes: 1, stamps: [{ name: 'Café 1', confirmed: true }, { name: 'Café 2', confirmed: false }] });
  });

  it('classement : public/privé × participe/ne participe pas ; cafés confirmés puis woffees ; rang « Toi » même hors classement', async () => {
    // u1 : public, participe, 2 confirmés. u2 : privé, participe, 1 confirmé + beaucoup de déclarées.
    // u3 : public, ne participe pas, 3 confirmés. u4 : privé, ne participe pas, 3 confirmés.
    await seedUser(db, 'u4');
    for (const i of [1, 2]) await addVisit(db, 'u1', { cafeId: `k${i}`, visitedOn: '2026-12-01', position: at(i) });
    await addVisit(db, 'u2', { cafeId: 'k1', visitedOn: '2026-12-01', position: at(1) });
    for (const i of [2, 3, 4, 5, 6]) await addVisit(db, 'u2', { cafeId: `k${i}`, visitedOn: '2026-12-01' });
    for (const u of ['u3', 'u4']) for (const i of [1, 2, 3]) await addVisit(db, u, { cafeId: `k${i}`, visitedOn: '2026-12-01', position: at(i) });
    await updateProfile(db, 'u1', { handle: 'une', profilePublic: true, rankingOptIn: true });
    await updateProfile(db, 'u2', { handle: 'deux', rankingOptIn: true });
    await updateProfile(db, 'u3', { handle: 'trois', profilePublic: true });
    await updateProfile(db, 'u4', { handle: 'quatre' });

    const rows = await leaderboard(db, { limit: 10 });
    // Trophée de l'en-tête : le même compte de participants que le classement.
    expect([await hasRanked(db, rows.length), await hasRanked(db, rows.length + 1)]).toEqual([true, false]);
    expect(rows).toEqual([
      { rank: 1, handle: 'une', cafes: 2, woffees: 60, linked: true },
      { rank: 2, handle: 'deux', cafes: 1, woffees: 55, linked: false }, // profil privé : pas de lien
    ]);
    for (const r of rows) expect(Object.keys(r).sort()).toEqual(['cafes', 'handle', 'linked', 'rank', 'woffees']); // allowlist publique
    expect(await publicProfile(db, 'deux')).toBeNull(); // participer n'ouvre pas la page membre
    expect(await publicProfile(db, 'trois')).not.toBeNull();
    expect(await rankOf(db, 'u3')).toEqual({ rank: 1, cafes: 3, woffees: 90, profilePublic: true, rankingOptIn: false, next: null });
    expect(await rankOf(db, 'u4')).toEqual({ rank: 1, cafes: 3, woffees: 90, profilePublic: false, rankingOptIn: false, next: null });
    expect((await leaderboard(db, { cityId: 'lg' })).map((r) => r.handle)).toEqual(['une', 'deux']);
    expect(await leaderboard(db, { cityId: 'ailleurs' })).toEqual([]);

    // Retrait : disparaît aussitôt, profil public inchangé.
    expect(await updateProfile(db, 'u1', { rankingOptIn: false })).toEqual({ handle: 'une', profilePublic: true, rankingOptIn: false });
    expect((await leaderboard(db)).map((r) => r.handle)).toEqual(['deux']);
    expect((await rankOf(db, 'u2'))?.rank).toBe(1);
  });

  it('écart avec le participant juste devant : seuls les participants sont nommés ; passer devant ou rejoindre selon l’égalité', async () => {
    await seedUser(db, 'u4');
    // une : 3 cafés. deux : 1 café + 5 déclarées (55 W). trois : 3 cafés, hors classement. u4 (quatre) : 1 café (30 W).
    for (const i of [1, 2, 3]) await addVisit(db, 'u1', { cafeId: `k${i}`, visitedOn: '2026-12-01', position: at(i) });
    await addVisit(db, 'u2', { cafeId: 'k1', visitedOn: '2026-12-01', position: at(1) });
    for (const i of [2, 3, 4, 5, 6]) await addVisit(db, 'u2', { cafeId: `k${i}`, visitedOn: '2026-12-01' });
    for (const i of [1, 2, 3]) await addVisit(db, 'u3', { cafeId: `k${i}`, visitedOn: '2026-12-01', position: at(i) });
    await addVisit(db, 'u4', { cafeId: 'k1', visitedOn: '2026-12-01', position: at(1) });
    await updateProfile(db, 'u1', { handle: 'une', rankingOptIn: true });
    await updateProfile(db, 'u2', { handle: 'deux', rankingOptIn: true });
    await updateProfile(db, 'u3', { handle: 'trois', profilePublic: true }); // public mais hors classement : jamais nommé
    await updateProfile(db, 'u4', { handle: 'quatre', rankingOptIn: true });

    expect((await rankOf(db, 'u1'))?.next).toBeNull(); // personne devant ; trois (3 cafés, autant de woffees) ne participe pas
    // Autant de cafés, deux mène aux woffees : un café de plus suffit pour passer devant.
    expect(await rankOf(db, 'u4')).toMatchObject({ rank: 3, next: { handle: 'deux', cafes: 1, passes: true } });
    // Deux cafés d'écart et moins de woffees (55 contre 90) : deux cafés de plus la rejoignent, sans garantie de passer devant.
    expect(await rankOf(db, 'u2')).toMatchObject({ rank: 2, woffees: 55, next: { handle: 'une', cafes: 2, passes: false } });
    await db.insert(s.woffeeLedger).values({ id: 'bonus', userId: 'u2', amount: 35, reason: 'badge', ref: 'x', createdAt: NOW });
    expect((await rankOf(db, 'u2'))?.next).toEqual({ handle: 'une', cafes: 2, passes: true }); // 90 contre 90 : les cafés à venir feront la différence
    // Sans café confirmé : pas de rang, mais l'écart avec le dernier classé.
    await seedUser(db, 'u5');
    expect(await rankOf(db, 'u5')).toMatchObject({ rank: null, next: { handle: 'quatre', cafes: 1, passes: false } });
  });

  it('classement du mois : cafés confirmés et woffees gagnés depuis le 1er, heure de Bruxelles ; vide en début de mois', async () => {
    expect(monthStart(new Date('2026-12-22T10:00:00Z')).toISOString()).toBe('2026-11-30T23:00:00.000Z'); // hiver, UTC+1
    expect(monthStart(new Date('2026-06-30T22:30:00Z')).toISOString()).toBe('2026-06-30T22:00:00.000Z'); // déjà le 1er juillet à Bruxelles, UTC+2
    const since = monthStart(new Date('2026-12-22T10:00:00Z'));
    const visit = (id: string, userId: string, cafeId: string, visitedOn: string, confirmedAt: Date | null) =>
      db.insert(s.visits).values({ id, userId, cafeId, visitedOn, confirmation: 'confirmed', createdAt: NOW, confirmedAt });
    const gain = (id: string, userId: string, amount: number, reason: string, createdAt: Date) =>
      db.insert(s.woffeeLedger).values({ id, userId, amount, reason, ref: id, createdAt });
    const nov = new Date('2026-11-30T22:59:00Z'), dec = new Date('2026-11-30T23:00:00Z'); // 23 h 59 le 30 novembre, minuit le 1er décembre
    await updateProfile(db, 'u1', { handle: 'une', rankingOptIn: true });
    await updateProfile(db, 'u2', { handle: 'deux', rankingOptIn: true });
    // une : 3 cafés en novembre (dont un sans heure de confirmation), rien en décembre.
    await visit('a1', 'u1', 'k1', '2026-11-30', nov); await visit('a2', 'u1', 'k2', '2026-11-30', null); await visit('a3', 'u1', 'k3', '2026-11-12', null);
    await gain('g1', 'u1', 90, 'visit', nov);
    expect(await leaderboard(db, { since })).toEqual([]); // début de mois : état vide, pas de report du mois passé
    expect(await rankOf(db, 'u1', { since })).toMatchObject({ rank: null, cafes: 0, woffees: 0, next: null });
    // deux : 1 café en décembre dès minuit ; une revient dans un café déjà visité (il compte ce mois-ci) et en confirme un le 1er sans heure.
    await visit('b1', 'u2', 'k1', '2026-12-01', dec); await gain('g2', 'u2', 30, 'visit', dec);
    await visit('a4', 'u1', 'k1', '2026-12-05', new Date('2026-12-05T09:00:00Z')); await visit('a5', 'u1', 'k4', '2026-12-01', null);
    await gain('g3', 'u1', 40, 'visit', new Date('2026-12-05T09:00:00Z'));
    await gain('g4', 'u1', -200, 'sticker', new Date('2026-12-06T09:00:00Z')); // un achat en boutique ne retire rien au mois
    expect(await leaderboard(db, { since })).toEqual([
      { rank: 1, handle: 'une', cafes: 2, woffees: 40, linked: false },
      { rank: 2, handle: 'deux', cafes: 1, woffees: 30, linked: false },
    ]);
    expect(await rankOf(db, 'u2', { since })).toMatchObject({ rank: 2, cafes: 1, woffees: 30, next: { handle: 'une', cafes: 1, passes: false } });
    expect((await leaderboard(db))[0]).toMatchObject({ handle: 'une', cafes: 4, woffees: -70 }); // le classement global, lui, ne change pas de règle
  });

  it('classement : participer exige un pseudo, effacer le pseudo d’un participant est refusé', async () => {
    await expect(updateProfile(db, 'u1', { rankingOptIn: true })).rejects.toMatchObject({ status: 422 });
    await updateProfile(db, 'u1', { handle: 'une', rankingOptIn: true });
    await expect(updateProfile(db, 'u1', { handle: null })).rejects.toMatchObject({ status: 422 });
    expect((await db.select({ p: s.user.profilePublic }).from(s.user).where(eq(s.user.id, 'u1')).get())!.p).toBe(false); // aucun profil réactivé
  });
});

describe('boutique', () => {
  const give = (userId: string, amount: number) => db.insert(s.woffeeLedger).values({ id: crypto.randomUUID(), userId, amount, reason: 'test', ref: crypto.randomUUID(), createdAt: NOW });
  const offer = (stock = 5, cost = '40') => createOffer(db, { cafe: 'k1', titre: 'Un cookie', prix: cost, stock: String(stock) });

  it('café fermé ou offre arrêtée : plus rien en vente ni d’échange, le solde ne bouge pas', async () => {
    const o = await offer();
    await db.insert(s.woffeeLedger).values({ id: 'ferme', userId: 'u1', amount: 100, reason: 'visit', ref: 'ferme', createdAt: NOW });
    const refused = async () => {
      expect(await activeOffers(db)).toHaveLength(0);
      await expect(redeem(db, 'u1', o.id)).rejects.toMatchObject({ status: 404 });
      expect(await balance(db, 'u1')).toBe(100);
    };
    for (const status of ['closed', 'temp_closed'] as const) { await db.update(s.cafes).set({ status }).where(eq(s.cafes.id, 'k1')); await refused(); }
    await db.update(s.cafes).set({ status: 'published' }).where(eq(s.cafes.id, 'k1'));
    await appliquer(db, 'offre statut', { offre: o.id, statut: 'archived' });
    await refused();
    await appliquer(db, 'offre statut', { offre: o.id, statut: 'active' });
    expect((await redeem(db, 'u1', o.id)).balance).toBe(60);
  });

  it('échange : code lisible, stock − 1, écriture négative', async () => {
    const o = await offer();
    await give('u1', 100);
    const r = await redeem(db, 'u1', o.id);
    expect(r.code).toMatch(/^[A-HJ-NP-Z2-9]{4}-[A-HJ-NP-Z2-9]{4}$/);
    expect(r.balance).toBe(60);
    expect((await db.select().from(s.offers))[0].stock).toBe(4);
    expect((await activeOffers(db)).map((x) => x.id)).toEqual([o.id]);
  });

  it('bon acquis : on le retrouve à utiliser même stock épuisé puis offre retirée ; un code comptoir ne prouve aucun usage', async () => {
    const o = await offer(1);
    await give('u1', 100);
    const r = await redeem(db, 'u1', o.id);
    const mine = async () => activeBonsOf(await myRedemptions(db, 'u1'), o.id, NOW);
    expect((await db.select().from(s.offers))[0].stock).toBe(0);
    expect((await mine()).map((b) => b.id)).toEqual([r.id]);
    await appliquer(db, 'offre statut', { offre: o.id, statut: 'archived' });
    expect(await activeOffers(db, NOW, { soldOut: true })).toHaveLength(0);
    expect((await mine()).map((b) => b.id)).toEqual([r.id]);
    await db.update(s.offers).set({ counterCode: 'COMPTOIR' }).where(eq(s.offers.id, o.id));
    expect(await mine()).toMatchObject([{ counter: true, code: 'COMPTOIR', usedAt: null }]);
    expect(await balance(db, 'u1')).toBe(60); // consulter ne débite rien
  });

  it('solde insuffisant : rien n’est écrit', async () => {
    const o = await offer();
    await give('u1', 39);
    await expect(redeem(db, 'u1', o.id)).rejects.toMatchObject({ status: 422 });
    expect(await db.select().from(s.redemptions)).toHaveLength(0);
    expect((await db.select().from(s.offers))[0].stock).toBe(5);
    expect(await balance(db, 'u1')).toBe(39);
  });

  it('stock épuisé et offre hors dates', async () => {
    const o = await offer(1);
    await give('u1', 100);
    await give('u2', 100);
    await redeem(db, 'u1', o.id);
    await expect(redeem(db, 'u2', o.id)).rejects.toMatchObject({ status: 409 });
    expect(await balance(db, 'u2')).toBe(100);
    const later = await createOffer(db, { cafe: 'k1', titre: 'Plus tard', prix: '1', stock: '1', debut: '2099-01-01' });
    await expect(redeem(db, 'u2', later.id)).rejects.toMatchObject({ status: 404 });
    await expect(createOffer(db, { cafe: 'k1', titre: 'x', prix: '0', stock: '1' })).rejects.toThrow(OpsError);
  });

  it('validation par le gérant : code à usage unique, gérant d’un autre café refusé', async () => {
    const o = await offer();
    await give('u1', 100);
    const { code } = await redeem(db, 'u1', o.id);
    await db.insert(s.businessManagers).values([
      { cafeId: 'k1', userId: 'u2', grantedAt: NOW },
      { cafeId: 'k2', userId: 'u3', grantedAt: NOW },
    ]);
    await expect(validateCode(db, 'u3', code)).rejects.toMatchObject({ status: 403 });
    await expect(validateCode(db, 'u2', 'ZZZZ-ZZZZ')).rejects.toMatchObject({ status: 404 });
    expect(await validateCode(db, 'u2', code.toLowerCase().replace('-', ' '))).toMatchObject({ title: 'Un cookie', cafeId: 'k1' });
    await expect(validateCode(db, 'u2', code)).rejects.toBeInstanceOf(ShopError);
    await expect(validateCode(db, 'u2', code)).rejects.toMatchObject({ status: 409 });
  });
});
