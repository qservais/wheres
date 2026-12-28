import { env } from 'cloudflare:workers';
import { beforeEach, describe, expect, it } from 'vitest';
import { and, eq } from 'drizzle-orm';
import type { Db } from '../../src/db/client';
import * as s from '../../src/db/schema';
import { deleteAccount, exportAccount } from '../../src/domain/account';
import { BADGE_RULES, evaluateBadges } from '../../src/domain/badges';
import { createClaim, decideClaim } from '../../src/domain/claims';
import { OPS_ACTOR } from '../../src/domain/audit';
import { answerQuestion, awardEclaireurs, type ContributionKind, DAILY_MAX, ECLAIREUR_STICKERS, myContributions, offerQuestion, purgeContributionPhotos, questionFor, readPayload, similarCafes, submitContribution, withdrawContribution } from '../../src/domain/contributions';
import { acceptContribution, closeContribution, closeTwins, compare, contributionScreen, decisions, listContributions, pendingContributions, reopenContribution, questionAnswers, reconcileStickers, reviewContribution, showContribution, toReopen, undoContribution } from '../../src/domain/contribution-review';
import { behaviours, retour14 } from '../../scripts/ops/behaviours';
import { alertClosure, sendContributionDigest } from '../../src/domain/contribution-mails';
import type { Mail } from '../../src/lib/email';
import { POST as postQuestion } from '../../src/pages/api/contributions/question';
import { POST as postContribution } from '../../src/pages/api/contributions/index';
import { timeText, toTime } from '../../src/lib/saisie';
import { GET as getPhoto } from '../../src/pages/api/gestion/photo/[id]';
import { POST as postDecision } from '../../src/pages/api/gestion/contributions';
import { GET as getMedia } from '../../src/pages/media/[...key].webp';
import { execute } from '../../src/domain/ops/engine';
import { cafeStatut } from '../../src/domain/ops/cafes';
import { apiCtx, NOW, seedUser, seedWorld } from '../helpers/fixtures';

const JPEG = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 0, 0x10, 0x4a, 0x46, 0x49, 0x46, 0, 1, 1, 0, 0, 1]);
const WEBP = new TextEncoder().encode('RIFF\0\0\0\0WEBPVP8 net');
const TODAY = '2026-12-24', SRC = { source: 'https://cafe.example/horaires' };
const photo = () => new File([JPEG], 'p.jpg', { type: 'image/jpeg' });
const io = { bucket: env.MEDIA, reencode: async () => WEBP.buffer as ArrayBuffer };

let db: Db, n = 0;
beforeEach(async () => {
  await reset();
  db = await seedWorld(4);
  for (const u of ['u1', 'u2', 'own']) await seedUser(db, u);
  n = 0;
});

const form = (f: Record<string, string | string[]>) => { const fd = new FormData(); for (const [k, v] of Object.entries(f)) for (const x of [v].flat()) fd.append(k, x); return fd; };
const read = (kind: ContributionKind, f: Record<string, string | string[]>) => readPayload(kind, form(f), TODAY);
async function send(kind: ContributionKind, f: Record<string, string | string[]>, o: { user?: string; cafe?: string | null; photo?: File; key?: string; distinct?: boolean } = {}) {
  return submitContribution(db, o.user ?? 'u1', { cafeId: o.cafe === undefined ? 'k1' : o.cafe, clientKey: o.key ?? `cle-${++n}-0000`, payload: read(kind, f), photo: o.photo, distinct: o.distinct }, io, new Date(+NOW + n * 1000));
}
const accept = (id: string, o = {}) => acceptContribution(db, env.MEDIA, id, { ...SRC, ...o }, true);
const hours = (cafeId: string, weekday?: number) => db.select({ d: s.openingHours.weekday, o: s.openingHours.opens, c: s.openingHours.closes }).from(s.openingHours)
  .where(and(eq(s.openingHours.cafeId, cafeId), weekday === undefined ? undefined : eq(s.openingHours.weekday, weekday))).orderBy(s.openingHours.weekday, s.openingHours.opens);
const cafe = async (id: string) => (await db.select().from(s.cafes).where(eq(s.cafes.id, id)).get())!;
const seedHours = (cafeId = 'k1') => db.insert(s.openingHours).values([0, 1, 2, 3, 4].map((weekday) => ({ cafeId, weekday, opens: '09:00', closes: '17:00', source: 'https://x.example', verifiedAt: new Date('2026-01-05') })));
const TUESDAY = { jour: '1', j1: 'open', 'j1-o1': '08:00', 'j1-c1': '12:00', 'j1-deux': 'oui', 'j1-o2': '13:30', 'j1-c2': '18:00' };

describe('saisie', () => {
  it('heures écrites comme on les dit, dates en trois listes', () => {
    for (const [a, b] of [['830', '08:30'], ['0830', '08:30'], ['8h30', '08:30'], ['8 h', '08:00'], ['18', '18:00'], ['23:59', '23:59'], ['8:30 PM', '20:30'], ['12:15 am', '00:15'], ['07:30 AM', '07:30'], ['25:00', '25:00'], ['8:75', '8:75'], ['13 pm', '13 pm'], ['midi', 'midi']]) expect(toTime(a), a).toBe(b);
    expect([timeText('17:30'), timeText('17:30', 'nl')]).toEqual(['17:30', '17:30']);
    expect(timeText('17:30', 'en')).toMatch(/^05:30\sPM$/);
    expect(toTime(timeText('17:30', 'en'))).toBe('17:30');
    expect(read('exception', { 'date-j': '3', 'date-m': '1', 'date-a': '2027', etat: 'closed' })).toMatchObject({ date: '2027-01-03' });
    expect(() => read('exception', { 'date-j': '31', 'date-m': '2', 'date-a': '2027', etat: 'closed' })).toThrow('contrib.err.date');
    expect(() => read('closure', { etat: 'temporary', 'au-j': '3', 'au-m': '', 'au-a': '2027' })).toThrow('contrib.err.date');
    expect(read('closure', { etat: 'temporary', 'au-j': '', 'au-m': '', 'au-a': '2027' })).toMatchObject({ to: null });
  });
});

describe('envoi', () => {
  it('refuse les formulaires incomplets, avec un message à la bonne question', () => {
    const cases: [ContributionKind, Record<string, string>, string][] = [
      ['hours', {}, 'day'], ['hours', { jour: '1' }, 'hours'], ['hours', { jour: '1', j1: 'open', 'j1-o1': '08:00' }, 'hours'], ['hours', { ...TUESDAY, 'j1-o2': '11:00' }, 'hours'],
      ['exception', { date: '2026-12-23', etat: 'closed' }, 'date'], ['exception', { date: '2027-02-31', etat: 'closed' }, 'date'],
      ['closure', { etat: 'permanent' }, 'reason'], ['closure', { etat: 'temporary', du: '2027-02-02', au: '2027-01-01' }, 'date'],
      ['address', { adresse: 'Rue 9' }, 'choice'], ['attribute', { attribut: 'constructor', valeur: 'yes' }, 'choice'], ['other', { texte: 'ok' }, 'text'],
      ['photo', { usage: 'gallery', droits: 'oui', publication: 'oui', credit: 'Ana' }, 'rights'], ['photo', { usage: 'gallery', droits: 'oui', publication: 'oui', personnes: 'oui' }, 'credit'],
      ['new_place', { nom: 'Kopi', ville: 'Liège' }, 'where'], ['new_place', { nom: 'Kopi', ville: 'Liège', lien: 'javascript:alert(1)' }, 'link'],
    ];
    for (const [kind, f, key] of cases) expect(() => read(kind, f), JSON.stringify(f)).toThrow(`contrib.err.${key}`);
  });

  it('un double envoi, simultané ou non, ne crée qu’une proposition', async () => {
    const [a, b] = await Promise.all([send('attribute', { attribut: 'chiens', valeur: 'yes' }, { key: 'meme-cle-1' }), send('attribute', { attribut: 'chiens', valeur: 'yes' }, { key: 'meme-cle-1' })]);
    const c = await send('attribute', { attribut: 'chiens', valeur: 'yes' }, { key: 'autre-cle-2' }); // même contenu, encore en attente
    expect(new Set([a.id, b.id, c.id]).size).toBe(1);
    expect(await db.select().from(s.contributions)).toHaveLength(1);
  });

  it('nouveau café : montre les fiches ressemblantes, accepte une autre adresse, garde les accents', async () => {
    await expect(send('new_place', { nom: 'CAFÉ 2', ville: 'liege', adresse: 'Rue Neuve 9' }, { cafe: null })).rejects.toMatchObject({ status: 409, matches: [{ id: 'k2' }] });
    expect((await similarCafes(db, 'fr', { name: 'Tout autre nom', city: 'Liège', address: '3, rue' })).map((m) => m.id)).toEqual(['k3']);
    expect((await send('new_place', { nom: 'CAFÉ 2', ville: 'liege', adresse: 'Rue Neuve 9' }, { cafe: null, distinct: true })).created).toBe(true);
    expect((await send('new_place', { nom: 'Zinc', ville: 'Namur', lien: 'https://zinc.example' }, { cafe: null })).created).toBe(true);
  });

  it('un café caché n’est pas corrigeable, et un membre a une limite par jour', async () => {
    await db.update(s.cafes).set({ status: 'draft' }).where(eq(s.cafes.id, 'k4'));
    await expect(send('other', { texte: 'Bonjour à vous' }, { cafe: 'k4' })).rejects.toMatchObject({ status: 404 });
    for (let i = 0; i < DAILY_MAX; i++) await send('other', { texte: `Précision ${i}` });
    await expect(send('other', { texte: 'Une de trop' })).rejects.toMatchObject({ status: 429 });
  });

  it('API : invité refusé, module sans réencodage : aucune photo gardée', async () => {
    const req = (f: Record<string, string>, file?: File) => { const fd = form(f); if (file) fd.set('photo', file); return new Request('https://wheres.coffee/api/contributions/', { method: 'POST', body: fd, headers: { accept: 'application/json' } }); };
    const f = { type: 'attribute', cafeId: 'k1', cle: 'api-cle-0001', attribut: 'brunch', valeur: 'yes' };
    await expect(Promise.resolve().then(() => postContribution(apiCtx(req(f), null)))).rejects.toMatchObject({ response: { status: 401 } });
    expect((await postContribution(apiCtx(req(f), { id: 'u1' }))).status).toBe(201);
    expect((await postContribution(apiCtx(req(f), { id: 'u1' }))).status).toBe(200);
    const bad = await postContribution(apiCtx(req({ ...f, cle: 'api-cle-0002', attribut: 'x' }), { id: 'u1' }));
    expect([bad.status, (await bad.json() as { error: string }).error]).toEqual([422, 'contrib.err.choice']);
    await expect(submitContribution(db, 'u1', { cafeId: 'k1', clientKey: 'photo-ko-01', payload: read('photo', { usage: 'proof' }), photo: photo() }, { bucket: env.MEDIA, reencode: async () => { throw new Error('quota'); } })).rejects.toMatchObject({ status: 503 });
    await expect(submitContribution(db, 'u1', { cafeId: 'k1', clientKey: 'photo-ko-02', payload: read('photo', { usage: 'proof' }), photo: new File(['<svg onload=x>'], 'x.jpg') }, io)).rejects.toMatchObject({ key: 'contrib.err.photo' });
    expect((await env.MEDIA.list({ prefix: 'contrib/' })).objects).toHaveLength(0);
  });
});

describe('revue', () => {
  it('mardi à deux créneaux : rien sans --apply, puis seul le mardi change, et l’annulation rend l’ancien', async () => {
    await seedHours();
    const { id } = await send('hours', TUESDAY);
    const before = await hours('k1');
    expect(await acceptContribution(db, env.MEDIA, id, SRC, false)).toMatchObject({ avant: 'mardi : 09:00-17:00', apres: 'mardi : 08:00-12:00 et 13:30-18:00', applique: false });
    expect(await hours('k1')).toEqual(before);
    await accept(id);
    expect(await hours('k1', 1)).toEqual([{ d: 1, o: '08:00', c: '12:00' }, { d: 1, o: '13:30', c: '18:00' }]);
    expect((await hours('k1')).filter((h) => h.d !== 1)).toEqual(before.filter((h) => h.d !== 1));
    await expect(accept(id)).rejects.toThrow(/déjà traitée/);
    await undoContribution(db, env.MEDIA, id, {}, true);
    expect(await hours('k1')).toEqual(before);
    expect((await myContributions(db, 'u1'))[0].status).toBe('cancelled');
  });

  it('la fiche a changé entre-temps : bloque, puis « review » repart de la valeur actuelle', async () => {
    await seedHours();
    const { id } = await send('hours', TUESDAY);
    await db.update(s.openingHours).set({ closes: '19:00' }).where(and(eq(s.openingHours.cafeId, 'k1'), eq(s.openingHours.weekday, 1)));
    await expect(accept(id)).rejects.toThrow(/a changé/);
    expect((await showContribution(db, id)).aChange).toBe(true);
    await reviewContribution(db, id, true);
    await accept(id);
    expect(await hours('k1', 1)).toHaveLength(2);
    // Et une annulation n'écrase pas le changement d'un autre.
    await db.delete(s.openingHours).where(and(eq(s.openingHours.cafeId, 'k1'), eq(s.openingHours.weekday, 1)));
    await expect(undoContribution(db, env.MEDIA, id, {}, true)).rejects.toThrow(/a changé depuis/);
  });

  it('deux décisions en même temps : une seule passe, un seul sticker', async () => {
    const { id } = await send('attribute', { attribut: 'terrasse', valeur: 'yes' });
    const res = await Promise.allSettled([accept(id), accept(id), closeContribution(db, id, 'refused', { reason: 'non' }, true)]);
    expect(res.filter((r) => r.status === 'fulfilled')).toHaveLength(1);
    expect((await cafe('k1')).tags.filter((t) => t === 'terrasse').length).toBeLessThanOrEqual(1);
    expect((await db.select().from(s.auditLog)).filter((a) => a.entity === 'contribution')).toHaveLength(1);
  });

  it('horaires : jour inconnu à compléter, fiche sans horaires à remplir en entier, valeur corrigée contrôlée', async () => {
    const { id } = await send('hours', { jour: '1', j1: 'unknown' });
    await expect(accept(id)).rejects.toThrow(/--valeur/);
    await expect(accept(id, { value: '{"days":{"1":[]}}' })).rejects.toThrow(/sept jours/);
    await expect(accept(id, { value: '{"days":{"1":[{"opens":"25:00","closes":"26:00"}]}}' })).rejects.toThrow(/refusée/);
    await seedHours();
    await reviewContribution(db, id, true);
    await accept(id, { value: '{"days":{"1":[]}}' });
    expect(await hours('k1', 1)).toEqual([]);
    expect(await hours('k1')).toHaveLength(4);
  });

  it('exception datée : la semaine ne bouge pas', async () => {
    await seedHours();
    const { id } = await send('exception', { date: '2026-12-31', etat: 'open', 'ex-o1': '10:00', 'ex-c1': '14:00' });
    await accept(id);
    expect(await hours('k1')).toHaveLength(5);
    expect(await db.select().from(s.openingExceptions)).toMatchObject([{ date: '2026-12-31', closed: false, opens: '10:00', status: 'approved' }]);
    await undoContribution(db, env.MEDIA, id, {}, true);
    expect(await db.select().from(s.openingExceptions)).toHaveLength(0);
  });

  it('fermeture temporaire puis réouverture : statut, sélection de la ville et rappel', async () => {
    const items = async () => (await db.select().from(s.collectionItems).where(eq(s.collectionItems.cafeId, 'k1'))).length;
    const { id } = await send('closure', { etat: 'temporary', au: '2026-12-28' });
    await accept(id);
    expect([(await cafe('k1')).status]).toEqual(['temp_closed']);
    expect(await toReopen(db, '2026-12-28')).toHaveLength(0);
    expect(await toReopen(db, '2026-12-29')).toMatchObject([{ cafe: 'cafe-1' }]);
    await accept((await send('closure', { etat: 'reopened' })).id);
    expect([(await cafe('k1')).status, await items()]).toEqual(['published', 1]);
    await accept((await send('closure', { etat: 'permanent', texte: 'Vitrine vide' })).id);
    expect([(await cafe('k1')).status, await items()]).toEqual(['closed', 0]);
  });

  it('déménagement : position obligatoire ; café d’un gérant : accord obligatoire', async () => {
    const { id } = await send('address', { adresse: 'Rue Neuve 4', cp: '4000', demenage: 'oui' });
    await expect(accept(id)).rejects.toThrow(/--lat/);
    await accept(id, { lat: '50.65', lon: '5.58' });
    expect(await cafe('k1')).toMatchObject({ address: 'Rue Neuve 4', lat: 50.65, name: 'Café 1' });
    const claim = await createClaim(db, 'own', 'k2', { role: 'Propriétaire', proEmail: 'own@cafe.be', proofType: 'phone_callback', proofRef: '+3241234567' });
    await decideClaim(db, OPS_ACTOR, claim.id, 'verified');
    const mine = await send('attribute', { attribut: 'chiens', valeur: 'yes' }, { cafe: 'k2' });
    await expect(accept(mine.id)).rejects.toThrow(/gérant/);
    await accept(mine.id, { managerOk: true });
    expect((await cafe('k2')).tags).toContain('chiens');
  });

  it('équipement : ajouté sans doublon, retiré sans toucher aux autres', async () => {
    await db.update(s.cafes).set({ tags: ['chiens', 'brunch'] }).where(eq(s.cafes.id, 'k1'));
    await accept((await send('attribute', { attribut: 'chiens', valeur: 'yes' })).id);
    expect((await cafe('k1')).tags).toEqual(['chiens', 'brunch']);
    const no = await send('attribute', { attribut: 'chiens', valeur: 'no' });
    await accept(no.id);
    expect((await cafe('k1')).tags).toEqual(['brunch']);
    await undoContribution(db, env.MEDIA, no.id, {}, true);
    expect((await cafe('k1')).tags.sort()).toEqual(['brunch', 'chiens']);
    const idk = await send('attribute', { attribut: 'matcha', valeur: 'unknown' });
    await expect(accept(idk.id)).rejects.toThrow(/ne sait pas/);
    await accept(idk.id, { value: '{"value":"yes"}' });
    expect((await cafe('k1')).tags).toContain('matcha');
  });

  it('semblables et contradictoires, doublon et refus ne comptent pas', async () => {
    const a = await send('attribute', { attribut: 'brunch', valeur: 'yes' }), b = await send('attribute', { attribut: 'brunch', valeur: 'yes' }, { user: 'u2' }), c = await send('attribute', { attribut: 'brunch', valeur: 'no' }, { user: 'own' });
    const row = (await listContributions(db)).find((r) => r.id === a.id)!;
    expect([row.semblables, row.contradictoires]).toEqual([[b.id], [c.id]]);
    await accept(a.id);
    await closeContribution(db, b.id, 'duplicate', { of: a.id }, true);
    await expect(closeContribution(db, c.id, 'refused', {}, true)).rejects.toThrow(/--raison/);
    await closeContribution(db, c.id, 'refused', { reason: 'Vu sur place', note: 'note interne' }, true);
    expect((await db.select().from(s.userBadges)).map((r) => [r.userId, r.badgeId])).toEqual([['u1', 'coup-de-pouce']]);
    expect(JSON.stringify(await myContributions(db, 'own'))).toContain('Vu sur place');
    expect(JSON.stringify(await myContributions(db, 'own'))).not.toContain('note interne');
  });

  it('nouveau café : attribué une fois, à une fiche publiée', async () => {
    const a = await send('new_place', { nom: 'Kopi', ville: 'Liège', adresse: 'Quai 8' }, { cafe: null }), b = await send('new_place', { nom: 'Kopi', ville: 'Liège', adresse: 'Quai 8' }, { cafe: null, user: 'u2' });
    await expect(accept(a.id)).rejects.toThrow(/--cafe/);
    await db.update(s.cafes).set({ status: 'draft' }).where(eq(s.cafes.id, 'k4'));
    await expect(accept(a.id, { cafe: 'cafe-4' })).rejects.toThrow(/pas encore publié/);
    await db.update(s.cafes).set({ status: 'published' }).where(eq(s.cafes.id, 'k4'));
    expect(await accept(a.id, { cafe: 'cafe-4' })).toMatchObject({ nouveauxStickers: expect.arrayContaining(['denicheur-de-pepites']) });
    await expect(accept(b.id, { cafe: 'cafe-4' })).rejects.toThrow(/déjà attribué/);
  });
});

describe('photos et vie privée', () => {
  it('justificatif jamais publié ; galerie publiée avec accords, retirée par l’annulation', async () => {
    const proof = await send('photo', { usage: 'proof' }, { photo: photo() });
    await accept(proof.id);
    expect(await db.select().from(s.cafeMedia)).toHaveLength(0);
    await expect(accept((await send('photo', { usage: 'proof' }, { photo: photo(), user: 'u2' })).id, { value: '{"use":"gallery","credit":"X"}' })).rejects.toThrow(/usage/);
    const g = await send('photo', { usage: 'gallery', droits: 'oui', publication: 'oui', personnes: 'oui', credit: 'Ana' }, { photo: photo() });
    await accept(g.id);
    const [m] = await db.select().from(s.cafeMedia);
    expect([m.author, m.cafeId, !!(await env.MEDIA.get(m.r2Key))]).toEqual(['Ana', 'k1', true]);
    await undoContribution(db, env.MEDIA, g.id, {}, true);
    expect([(await db.select().from(s.cafeMedia))[0].status, !!(await env.MEDIA.head(m.r2Key))]).toEqual(['removed', true]);
    // Reprise puis validée de nouveau : la même photo, à la même place.
    await reopenContribution(db, g.id);
    await accept(g.id);
    expect(await db.select().from(s.cafeMedia)).toEqual([m]);
  });

  it('un membre ne voit ni ne retire la proposition d’un autre ; un retrait efface la photo', async () => {
    const { id } = await send('photo', { usage: 'proof' }, { photo: photo() });
    expect(await myContributions(db, 'u2')).toEqual([]);
    expect(await withdrawContribution(db, env.MEDIA, 'u2', id)).toBe(false);
    expect(await withdrawContribution(db, env.MEDIA, 'u1', id)).toBe(true);
    expect((await env.MEDIA.list({ prefix: 'contrib/' })).objects).toHaveLength(0);
    await expect(accept(id)).rejects.toThrow(/déjà traitée/);
  });

  it('photo retirée de la fiche : effacée après 90 jours, au retrait par le membre ou avec son compte', async () => {
    const hide = async () => {
      const { id } = await send('photo', { usage: 'gallery', droits: 'oui', publication: 'oui', personnes: 'oui', credit: 'Ana' }, { photo: photo() });
      await accept(id);
      await undoContribution(db, env.MEDIA, id, {}, true);
      return id;
    };
    const files = async () => (await env.MEDIA.list({ prefix: 'cafes/' })).objects.length;
    await hide();
    await purgeContributionPhotos(db, env.MEDIA, new Date(Date.now() + 80 * 86_400_000));
    expect(await files()).toBe(1);
    await purgeContributionPhotos(db, env.MEDIA, new Date(Date.now() + 91 * 86_400_000));
    expect(await files()).toBe(0);
    const again = await hide();
    await reopenContribution(db, again);
    expect(await withdrawContribution(db, env.MEDIA, 'u1', again)).toBe(true);
    expect(await files()).toBe(0);
    await hide();
    await deleteAccount(db, env.MEDIA, 'u1');
    expect(await files()).toBe(0);
  });

  it('l’historique ne garde ni le mot du membre ni son crédit ; le nettoyage retire les copies plus anciennes', async () => {
    await accept((await send('attribute', { attribut: 'brunch', valeur: 'yes', texte: 'Signé Ana' })).id);
    await accept((await send('photo', { usage: 'gallery', droits: 'oui', publication: 'oui', personnes: 'oui', credit: 'Ana' }, { photo: photo() })).id);
    expect(JSON.stringify(await db.select().from(s.auditLog))).not.toContain('Ana');
    expect(JSON.stringify(await db.select().from(s.contributions))).toContain('Signé Ana');
    const old = { cafeId: 'k1', before: 'no', asked: { kind: 'attribute', value: 'yes', text: 'Signé Ana' }, published: { kind: 'photo', credit: 'Ana' } };
    await db.insert(s.auditLog).values([{ id: 'v1', actorId: 'x', action: 'contribution.accepted', entity: 'contribution', payload: old, createdAt: NOW }, { id: 'v2', actorId: 'x', action: 'cafe.set_status', entity: 'cafe', payload: { asked: { text: 'gardé' } }, createdAt: NOW }]);
    const clean = env.TEST_MIGRATIONS.find((m) => m.name.startsWith('0020'))!.queries.find((q) => q.includes('json_remove'))!;
    await env.DB.prepare(clean).run();
    const get = async (id: string) => (await db.select().from(s.auditLog).where(eq(s.auditLog.id, id)).get())!.payload;
    expect(await get('v1')).toEqual({ cafeId: 'k1', before: 'no', asked: { kind: 'attribute', value: 'yes' }, published: { kind: 'photo' } });
    expect(await get('v2')).toEqual({ asked: { text: 'gardé' } });
  });

  it('la note d’un gérant sur une date n’entre jamais dans l’historique, et le nettoyage retire les copies plus anciennes', async () => {
    const day = new Date(Date.now() + 5 * 86_400_000).toISOString().slice(0, 10), note = 'Note du gérant';
    const put = () => db.insert(s.openingExceptions).values({ id: 'ex1', cafeId: 'k1', date: day, closed: true, note, source: 'gérant', createdBy: 'own', status: 'approved' });
    await put();
    const { id } = await submitContribution(db, 'u1', { cafeId: 'k1', clientKey: 'exception-02', payload: readPayload('exception', form({ date: day, etat: 'open', 'ex-o1': '10:00', 'ex-c1': '12:00' })) }, io);
    await reviewContribution(db, id, true);
    await accept(id);
    await undoContribution(db, env.MEDIA, id, {}, true);
    expect((await db.select().from(s.openingExceptions).get())!.note).toBe(note); // la fiche, elle, la retrouve
    const rows = await db.select().from(s.auditLog);
    expect(rows.map((r) => r.action).sort()).toEqual(['contribution.accepted', 'contribution.cancelled', 'contribution.review']);
    expect(JSON.stringify(rows)).not.toContain(note);

    const raw = JSON.stringify([['ex1', 1, null, null, note, 'gérant', 'own', 'approved']]), kept = await send('attribute', { attribut: 'brunch', valeur: 'yes' });
    const row = (rid: string, action: string, entityId: string, payload: unknown) => ({ id: rid, actorId: 'x', action, entity: 'contribution', entityId, payload, createdAt: NOW });
    await db.insert(s.auditLog).values([row('r', 'contribution.review', id, { from: 'pending', before: raw, now: raw }), row('a', 'contribution.accepted', id, { cafeId: 'k1', before: raw }), row('c', 'contribution.cancelled', 'partie', { before: raw, after: raw, reason: null }), row('g', 'contribution.review', kept.id, { from: 'pending', before: 'no', now: 'yes' })]);
    for (const q of env.TEST_MIGRATIONS.find((m) => m.name.startsWith('0020'))!.queries.filter((x) => x.includes('json_remove'))) await env.DB.prepare(q).run();
    const after = await db.select().from(s.auditLog), of = (rid: string) => after.find((r) => r.id === rid)!.payload;
    expect([of('r'), of('a'), of('c'), of('g')]).toEqual([{ from: 'pending' }, { cafeId: 'k1' }, { reason: null }, { from: 'pending', before: 'no', now: 'yes' }]);
  });

  it('un gérant arrivé depuis : l’annulation demande qu’il soit prévenu ; arrivé pendant la décision : rien n’est écrit', async () => {
    const arrive = () => db.insert(s.businessManagers).values({ cafeId: 'k1', userId: 'own', grantedAt: new Date() });
    // Le gérant arrive juste après la lecture, avant la transaction.
    const during = new Proxy(db, { get: (t, k) => (k === 'batch' ? async (w: never) => { await arrive(); return t.batch(w); } : Reflect.get(t, k)) }) as Db;
    const { id } = await send('attribute', { attribut: 'brunch', valeur: 'yes' });
    await expect(acceptContribution(during, env.MEDIA, id, SRC, true)).rejects.toThrow(/pendant la décision/);
    expect([(await cafe('k1')).tags, await db.select().from(s.auditLog)]).toEqual([[], []]);
    await db.delete(s.businessManagers);
    await accept(id);
    await expect(undoContribution(during, env.MEDIA, id, {}, true)).rejects.toThrow(/pendant la décision/);
    await expect(undoContribution(db, env.MEDIA, id, {}, true)).rejects.toThrow(/gérant/);
    expect((await cafe('k1')).tags).toEqual(['brunch']);
    await undoContribution(db, env.MEDIA, id, { managerOk: true }, true);
    expect((await cafe('k1')).tags).toEqual([]);
  });

  it('annuler une validation ne défait ni une confirmation plus récente, ni un choix fait depuis', async () => {
    const yes = { attribut: 'brunch', valeur: 'yes' }, at = (n: number) => new Date(Date.now() + n * 1000);
    const a = await send('attribute', yes), b = await send('attribute', yes, { user: 'u2' });
    await acceptContribution(db, env.MEDIA, a.id, SRC, true, at(1));
    await reviewContribution(db, b.id, true);
    await acceptContribution(db, env.MEDIA, b.id, SRC, true, at(2));
    await expect(undoContribution(db, env.MEDIA, a.id, {}, true, at(3))).rejects.toThrow(/plus tard/);
    expect((await cafe('k1')).tags).toContain('brunch');
    expect(await db.select().from(s.fieldSources)).toHaveLength(1);
    const shut = await send('closure', { etat: 'permanent', texte: 'Vitrine vide' }, { cafe: 'k2' });
    await acceptContribution(db, env.MEDIA, shut.id, SRC, true, at(4));
    for (const [i, statut] of ['published', 'closed'].entries()) await execute(db, cafeStatut, { cafe: 'k2', statut }, { channel: 'mac', confirmed: true }, at(5 + i));
    await expect(undoContribution(db, env.MEDIA, shut.id, {}, true, at(8))).rejects.toThrow(/plus récente/);
    expect((await cafe('k2')).status).toBe('closed');
  });

  it('deux clics sur « Valider » : une photo, et son fichier est là', async () => {
    const { id } = await send('photo', { usage: 'gallery', droits: 'oui', publication: 'oui', personnes: 'oui', credit: 'Ana' }, { photo: photo() });
    await Promise.allSettled([accept(id), accept(id)]);
    const media = await db.select().from(s.cafeMedia);
    expect([media.length, !!(await env.MEDIA.head(media[0].r2Key)), (await env.MEDIA.list({ prefix: 'cafes/' })).objects.length]).toEqual([1, true, 1]);
  });

  it('le nom du crédit part avec le compte, photo en ligne ou déjà effacée ; une photo masquée n’est plus servie', async () => {
    const gallery = { usage: 'gallery', droits: 'oui', publication: 'oui', personnes: 'oui', credit: 'Ana' };
    await accept((await send('photo', gallery, { photo: photo() })).id);
    const old = (await send('photo', gallery, { photo: photo() })).id;
    await accept(old);
    const key = (await db.select().from(s.cafeMedia)).at(-1)!.r2Key, served = async () => (await getMedia({ params: { key: key.replace(/\.webp$/, '') }, locals: {} } as never)).status;
    expect(await served()).toBe(200);
    await undoContribution(db, env.MEDIA, old, {}, true);
    expect(await served()).toBe(404);
    await purgeContributionPhotos(db, env.MEDIA, new Date(Date.now() + 91 * 86_400_000));
    await deleteAccount(db, env.MEDIA, 'u1');
    expect(JSON.stringify([await db.select().from(s.cafeMedia), await db.select().from(s.auditLog), await db.select().from(s.contributions)])).not.toContain('Ana');
  });

  it('annuler rend l’origine de la position et les sources d’avant, puis la proposition se reprend', async () => {
    const day = new Date('2026-01-05'), sources = () => db.select().from(s.fieldSources).orderBy(s.fieldSources.sourceUrl);
    await db.insert(s.fieldSources).values([{ cafeId: 'k1', field: 'brunch', sourceUrl: SRC.source, sourceType: 'site', verifiedAt: day }, { cafeId: 'k1', field: 'brunch', sourceUrl: 'https://z.example/', sourceType: 'vérifié par la rédaction', verifiedAt: day }]);
    const was = await sources();
    const { id } = await send('attribute', { attribut: 'brunch', valeur: 'yes' });
    await accept(id);
    expect(await sources()).not.toEqual(was);
    await undoContribution(db, env.MEDIA, id, {}, true);
    expect(await sources()).toEqual(was);
    await reopenContribution(db, id);
    await accept(id);
    expect((await cafe('k1')).tags).toContain('brunch');
    await db.update(s.cafes).set({ coordsSource: 'osm' }).where(eq(s.cafes.id, 'k2'));
    const before = await cafe('k2');
    const move = await send('address', { adresse: 'Rue Neuve 9', cp: '4000', demenage: 'oui' }, { cafe: 'k2' });
    await accept(move.id, { lat: '50.65', lon: '5.58' });
    expect((await cafe('k2')).coordsSource).not.toBe('osm');
    await undoContribution(db, env.MEDIA, move.id, {}, true);
    expect({ ...await cafe('k2'), updatedAt: 0 }).toEqual({ ...before, updatedAt: 0 });
  });

  it('purge à 90 jours : la photo part, la décision reste', async () => {
    const { id } = await send('photo', { usage: 'proof' }, { photo: photo() });
    await accept(id);
    const at = (days: number) => new Date(Date.now() + days * 86_400_000);
    expect(await purgeContributionPhotos(db, env.MEDIA, at(80))).toBe(0);
    expect(await purgeContributionPhotos(db, env.MEDIA, at(91))).toBe(1);
    expect((await env.MEDIA.list({ prefix: 'contrib/' })).objects).toHaveLength(0);
    expect((await myContributions(db, 'u1'))[0].status).toBe('accepted');
  });

  it('compte supprimé : l’export les contient, puis il ne reste que la correction, sans nom ni mot', async () => {
    await accept((await send('attribute', { attribut: 'brunch', valeur: 'yes', texte: 'Signé Ana' })).id);
    await send('photo', { usage: 'proof' }, { photo: photo() });
    expect(JSON.stringify(await exportAccount(db, 'u1'))).toContain('Signé Ana');
    await deleteAccount(db, env.MEDIA, 'u1');
    const left = await db.select().from(s.contributions);
    expect(left).toHaveLength(1);
    expect([left[0].userId, JSON.stringify(left[0]).includes('Ana')]).toEqual([null, false]);
    expect((await env.MEDIA.list({ prefix: 'contrib/' })).objects).toHaveLength(0);
    expect((await cafe('k1')).tags).toContain('brunch');
  });
});

describe('stickers', () => {
  it('chacun au seuil exact, une fois, sans woffees', async () => {
    const kindOf = { accepted: 'other', correction: 'attribute', hours: 'hours', new_place: 'new_place', photo: 'photo' } as const;
    for (const [id, [metric, target]] of Object.entries(ECLAIREUR_STICKERS)) {
      await db.delete(s.contributions); await db.delete(s.userBadges);
      const has = async () => (await db.select().from(s.userBadges)).filter((b) => b.badgeId === id).length;
      const add = async (from: number, to: number) => { for (let i = from; i < to; i++) await db.insert(s.contributions).values({ id: `${id}-${i}`, clientKey: `${id}-${i}`, userId: 'u1', cafeId: 'k1', kind: kindOf[metric], payload: {}, status: 'accepted', mediaId: metric === 'photo' ? `m${i}` : null, createdAt: NOW }); };
      await add(0, target - 1); await awardEclaireurs(db, 'u1', BADGE_RULES.version);
      expect(await has(), `${id} sous le seuil`).toBe(0);
      await add(target - 1, target); await awardEclaireurs(db, 'u1', BADGE_RULES.version);
      expect(await has(), `${id} au seuil`).toBe(1);
      await add(target, target + 1); await awardEclaireurs(db, 'u1', BADGE_RULES.version); await evaluateBadges(db, 'u1');
      expect(await has(), `${id} au-dessus`).toBe(1);
    }
    expect(await db.select().from(s.woffeeLedger)).toHaveLength(0);
  });

  it('une annulation signale le sticker, ne le retire pas ; reconcile rattrape une coupure', async () => {
    const { id } = await send('attribute', { attribut: 'brunch', valeur: 'yes' });
    await accept(id);
    expect(await undoContribution(db, env.MEDIA, id, {}, true)).toMatchObject({ stickersARevoir: ['coup-de-pouce'] });
    expect(await db.select().from(s.userBadges)).toHaveLength(1);
    await accept((await send('attribute', { attribut: 'matcha', valeur: 'yes' })).id);
    await db.delete(s.userBadges);
    expect((await reconcileStickers(db, true)).ecarts).toMatchObject([{ membre: 'u1', ajoutes: ['coup-de-pouce'] }]);
    expect((await reconcileStickers(db, true)).ecarts).toEqual([]);
  });
});

describe('question du ticket', () => {
  /** Des lundis, au même café tous les quatre. */
  const visit = async (i: number, confirmed = true) => {
    const v = { id: `v${i}`, cafeId: `k${(i % 4) + 1}`, visitedOn: new Date(Date.UTC(2026, 5, 1 + 7 * i)).toISOString().slice(0, 10) };
    await db.insert(s.visits).values({ ...v, userId: 'u1', confirmation: confirmed ? 'confirmed' : 'declared', createdAt: NOW });
    return v;
  };
  const DAY = 86_400_000;

  it('à la quatrième visite confirmée, une par semaine, stable au rechargement, sans suite après une réponse', async () => {
    await visit(20, false);
    for (let i = 1; i <= 3; i++) expect(await offerQuestion(db, 'u1', await visit(i), NOW)).toBeNull();
    const v4 = await visit(4);
    expect(await offerQuestion(db, 'u1', v4, NOW)).toBe('terrace');
    expect(await offerQuestion(db, 'u1', v4, NOW)).toBeNull(); // ticket relu : pas de seconde question
    expect(await questionFor(db, 'u1', 'v4')).toMatchObject({ field: 'terrace' });
    expect(await questionFor(db, 'u2', 'v4')).toBeNull();
    for (let i = 5; i <= 7; i++) await visit(i);
    expect(await offerQuestion(db, 'u1', await visit(8), new Date(+NOW + 3 * DAY))).toBeNull(); // moins d'une semaine
    expect(await offerQuestion(db, 'u1', { id: 'v8', cafeId: 'k1', visitedOn: '2026-12-21' }, new Date(+NOW + 8 * DAY))).toBe('dogs'); // même adresse : autre sujet
    expect(await answerQuestion(db, 'u2', 'v4', 'yes')).toBeNull();
    await answerQuestion(db, 'u1', 'v4', 'yes');
    expect(await answerQuestion(db, 'u1', 'v4', 'no')).toBeNull();
    expect(await questionFor(db, 'u1', 'v4')).toBeNull();
    expect(await questionAnswers(db)).toEqual([{ cafe: 'cafe-1', question: 'terrace', oui: 1, non: 0 }]);
    expect(await db.select().from(s.contributions)).toHaveLength(0);
    expect(await db.select().from(s.userBadges)).toHaveLength(0);
  });

  it('horaires seulement s’ils existent et sont anciens ; réglage respecté ; réponse par formulaire', async () => {
    await seedHours('k1');
    for (let i = 1; i <= 3; i++) await visit(i);
    const v = await visit(4);
    await db.update(s.user).set({ hideQuestions: true }).where(eq(s.user.id, 'u1'));
    expect(await offerQuestion(db, 'u1', v, NOW)).toBeNull();
    await db.update(s.user).set({ hideQuestions: false }).where(eq(s.user.id, 'u1'));
    expect(await offerQuestion(db, 'u1', v, NOW)).toBe('hours');
    expect(await questionFor(db, 'u1', 'v4')).toMatchObject({ weekday: 0, slots: [{ opens: '09:00', closes: '17:00' }] });
    const res = await postQuestion(apiCtx(new Request('https://wheres.coffee/api/contributions/question/', { method: 'POST', body: form({ visite: 'v4', reponse: 'no', next: '//evil.example' }) }), { id: 'u1' }));
    expect(res.headers.get('location')).toBe('/fr/contribuer/?cafe=k1&type=hours');
  });
});

/** Base et fichiers vidés entre deux tests. */
async function reset() {
  await env.DB.exec('PRAGMA foreign_keys = OFF');
  for (const t of ['contributions', 'contribution_prompts', 'user_badges', 'woffee_ledger', 'business_claims', 'business_managers', 'edit_requests', 'audit_log', 'opening_hours', 'opening_exceptions', 'cafe_media', 'account', 'visits', 'favorites', 'field_sources', 'collection_items', 'cafes']) {
    await env.DB.prepare(`DELETE FROM ${t}`).run().catch(() => {});
  }
  const objs = await env.MEDIA.list();
  if (objs.objects.length) await env.MEDIA.delete(objs.objects.map((o) => o.key));
}

describe('e-mails à la rédaction', () => {
  const H = 3_600_000, T0 = new Date('2026-12-25T06:00:00Z');
  const box: Mail[] = [], post = async (m: Mail) => { box.push(m); };
  const at = (id: string, ms: number) => db.update(s.contributions).set({ createdAt: new Date(+T0 + ms) }).where(eq(s.contributions.id, id));
  beforeEach(() => { box.length = 0; });

  it('fermeture : alerte immédiate, sans photo, mot libre ni membre ; une réouverture attend le matin', async () => {
    const { id } = await send('closure', { etat: 'permanent', texte: 'Mon voisin Jules me l’a dit' }, { photo: photo() });
    await alertClosure(db, id, post);
    expect(box).toHaveLength(1);
    expect(box[0]).toMatchObject({ to: 'contact@wheres.coffee', subject: expect.stringContaining('Fermeture signalée') });
    const all = JSON.stringify(box[0]);
    for (const secret of ['Jules', 'contrib/', 'u1@', 'attachments']) expect(all).not.toContain(secret);
    await alertClosure(db, (await send('other', { texte: 'Une autre précision' })).id, post);
    expect(box).toHaveLength(1);
    await expect(alertClosure(db, id, async () => { throw new Error('panne'); })).resolves.toBeUndefined();
  });

  it('récapitulatif : rien sans nouveauté, un seul rappel après 72 h, rien une fois la file vidée', async () => {
    const digest = (ms: number) => sendContributionDigest(db, new Date(+T0 + ms), post);
    expect(await digest(0)).toBe(false);
    const { id } = await send('attribute', { attribut: 'chiens', valeur: 'yes' });
    await at(id, H);
    expect([await digest(24 * H), await digest(24 * H + 1), await digest(48 * H), await digest(72 * H)]).toEqual([true, false, false, false]);
    expect([await digest(96 * H), await digest(120 * H)]).toEqual([true, false]);
    expect(box.map((m) => m.subject.includes('72 h'))).toEqual([false, true]);
    const late = await send('attribute', { attribut: 'matcha', valeur: 'yes' });
    await at(late.id, 130 * H);
    await closeContribution(db, late.id, 'refused', { reason: 'Le café dit non.' }, true);
    expect(await digest(144 * H)).toBe(false);
  });

  it('un envoi raté est repris le lendemain', async () => {
    const { id } = await send('attribute', { attribut: 'chiens', valeur: 'yes' });
    await at(id, -H);
    await expect(sendContributionDigest(db, T0, async () => { throw new Error('panne'); })).rejects.toThrow('panne');
    expect(await sendContributionDigest(db, new Date(+T0 + 24 * H), post)).toBe(true);
  });
});

describe('rapport des habitudes', () => {
  it('masque un groupe de moins de cinq membres et son complément', async () => {
    for (let i = 0; i < 8; i++) await seedUser(db, `m${i}`);
    const total = (await db.select().from(s.user).where(eq(s.user.role, 'user'))).length;
    const see = async (k: number) => {
      await db.delete(s.favoriteAdds);
      for (const { id } of (await db.select().from(s.user).where(eq(s.user.role, 'user'))).slice(0, k)) await db.insert(s.favoriteAdds).values({ userId: id, cafeId: 'k1', firstAddedAt: NOW });
      return (await behaviours(db)).report.exploration['garde des cafés à visiter'];
    };
    expect(total).toBe(11);
    expect(await see(0)).toBe('0 (0 %)');
    for (const k of [1, 4, 7, 10]) expect(await see(k)).toMatch('masqué');
    expect([await see(5), await see(6), await see(11)]).toEqual(['5 (45 %)', '6 (55 %)', '11 (100 %)']);
  });
});

describe('retour à 14 jours', () => {
  let v = 0;
  const visit = (userId: string, visitedOn: string, confirmation: 'confirmed' | 'declared' = 'confirmed', cafeId = 'k1') =>
    db.insert(s.visits).values({ id: `r${++v}`, userId, cafeId, visitedOn, confirmation, createdAt: NOW });
  const member = async (id: string, first: string, ...next: string[]) => { await seedUser(db, id); for (const d of [first, ...next]) await visit(id, d); };

  it('compte une fois un membre revenu tamponner un autre jour, de J+1 à J+14', async () => {
    await member('memeJour', '2026-12-01'); await visit('memeJour', '2026-12-01', 'confirmed', 'k2');
    await member('notee', '2026-12-01'); await visit('notee', '2026-12-05', 'declared');
    await member('j1', '2026-12-01', '2026-12-02');
    await member('j14', '2026-12-01', '2026-12-15');
    await member('j15', '2026-12-01', '2026-12-16');
    await member('deuxRetours', '2026-12-01', '2026-12-03', '2026-12-04');
    await member('limite', '2026-12-09', '2026-12-10'); // J+14 = hier : dernier premier tampon mesurable
    for (const id of ['a', 'b']) await member(id, '2026-12-01', '2026-12-08');
    for (const id of ['c', 'd']) await member(id, '2026-12-01');
    // Trop récents : leurs 14 jours ne sont pas complets, ils n'entrent pas dans le calcul.
    await member('recent', '2026-12-10', '2026-12-11');
    await member('hier', '2026-12-23', '2026-12-24');
    expect(await retour14(db, TODAY)).toBe('6 sur 11 (55 %)');
    expect(await retour14(db, TODAY, 1)).toMatch('masqué'); // la cohorte d'un seul jour ne garde que « limite »
    expect((await behaviours(db, TODAY)).retour14Jours).toEqual({ 'depuis le début': '6 sur 11 (55 %)', 'premiers tampons des 28 derniers jours mesurables': '6 sur 11 (55 %)' });
  });

  it('borne la cohorte de 28 jours et la masque quand la soustraire du total désignerait quelqu’un', async () => {
    for (let i = 0; i < 10; i++) await member(`n${i}`, '2026-12-01', ...(i < 5 ? ['2026-12-02'] : []));
    await member('ancien', '2026-11-11', '2026-11-12'); // la veille de la période : hors des 28 jours
    expect((await behaviours(db, TODAY)).retour14Jours).toEqual({ 'depuis le début': '6 sur 11 (55 %)', 'premiers tampons des 28 derniers jours mesurables': 'masqué (trop proche du total)' });
    expect(await retour14(db, TODAY, 28)).toBe('5 sur 10 (50 %)');
    for (let i = 0; i < 9; i++) await member(`a${i}`, '2026-11-11', ...(i < 4 ? ['2026-11-25'] : []));
    await member('premierJour', '2026-11-12');
    expect((await behaviours(db, TODAY)).retour14Jours).toEqual({ 'depuis le début': '10 sur 21 (48 %)', 'premiers tampons des 28 derniers jours mesurables': '5 sur 11 (45 %)' });
  });

  it('dit « non mesurable » sans recul et masque un petit groupe', async () => {
    expect(await retour14(db, TODAY)).toBe('non mesurable (aucun tampon)');
    await member('recent', '2026-12-20', '2026-12-21');
    expect(await retour14(db, TODAY)).toBe('non mesurable (aucun premier tampon avec 14 jours de recul, à réévaluer au plus tard le 2027-01-08)');
    for (const id of ['a', 'b', 'c', 'd', 'e', 'f']) await member(id, '2026-12-01', ...(id === 'a' ? ['2026-12-02'] : []));
    expect(await retour14(db, TODAY)).toMatch('masqué'); // un seul revenu sur six : il serait désigné
    expect(await retour14(db, '2027-03-01', 28)).toBe('non mesurable (aucun premier tampon dans la période)');
  });
});

describe('espace de gestion', () => {
  const as = (user: unknown, body?: Record<string, string | string[]>, params = {}, sessionStart = new Date()) => {
    const ctx = apiCtx(new Request('https://wheres.coffee/api/gestion/contributions/', { method: body ? 'POST' : 'GET', body: body && form(body), headers: { accept: body && user ? 'text/html' : 'application/json' } }), user, params), jar: any[] = [];
    ctx.locals.sessionStart = sessionStart; ctx.cookies = { set: (_: string, v: unknown) => jar.push(v) };
    return Object.assign(ctx, { jar });
  };
  const decide = async (user: unknown, body: Record<string, string | string[]>, start?: Date) => { const ctx = as(user, body, {}, start); const res = await postDecision(ctx) as Response; return { res, flash: ctx.jar[0] }; };
  const status = async (id: string) => (await db.select().from(s.contributions).where(eq(s.contributions.id, id)).get())!;

  it('ni la photo ni une décision sans le rôle administrateur', async () => {
    const { id } = await send('photo', { usage: 'proof' }, { photo: photo() });
    const boss = await seedUser(db, 'boss', 'admin'), member = { ...boss, id: 'u1', role: 'user' };
    for (const [user, code] of [[null, 401], [member, 404], [{ ...member, role: 'editor' }, 404]] as const) {
      await expect(Promise.resolve().then(() => getPhoto(as(user, undefined, { id })))).rejects.toMatchObject({ response: { status: code } });
      await expect(Promise.resolve().then(() => postDecision(as(user, { id, action: 'refuse', raison: 'non' })))).rejects.toMatchObject({ response: { status: code } });
    }
    expect((await status(id)).status).toBe('pending');
    const res = await getPhoto(as(boss, undefined, { id })) as Response;
    expect([res.status, res.headers.get('cache-control'), res.headers.get('content-type')]).toEqual([200, 'private, no-store', 'image/webp']);
    await res.arrayBuffer();
    // Session de plus de 24 h : rien n'est décidé avant une nouvelle connexion.
    const old = await decide(boss, { id, action: 'refuse', raison: 'non' }, new Date(Date.now() - 25 * 3_600_000));
    expect(old.res.headers.get('location')).toContain('erreur=confirmer');
    expect((await status(id)).status).toBe('pending');
  });

  it('valide une correction, regroupe les semblables, signe le journal, puis annule', async () => {
    await seedHours();
    const boss = await seedUser(db, 'boss', 'admin');
    const a = await send('hours', TUESDAY), b = await send('hours', TUESDAY, { user: 'u2' }), other = await send('hours', TUESDAY, { user: 'u2', cafe: 'k2' });
    expect((await contributionScreen(db, env.MEDIA, a.id)).twins).toMatchObject([{ id: b.id, same: true, open: true }]);
    const missing = await decide(boss, { id: a.id, action: 'accept' });
    expect(missing.flash).toMatchObject({ ok: false });
    expect(missing.flash.text).not.toMatch(/--/);
    // Le signalement d'un autre café glissé dans l'envoi ne suit pas.
    const { flash } = await decide(boss, { id: a.id, action: 'correct', source: 'appelé', jour: '1', j1: 'open', 'j1-o1': '7h30', 'j1-c1': '16', avec: [b.id, other.id] });
    expect(flash).toMatchObject({ ok: true });
    expect(flash.text).toContain('1 signalement');
    expect(await hours('k1', 1)).toEqual([{ d: 1, o: '07:30', c: '16:00' }]);
    expect(await status(b.id)).toMatchObject({ status: 'duplicate', duplicateOf: a.id, decidedBy: 'boss' });
    expect((await status(other.id)).status).toBe('pending');
    expect((await decisions(db, { id: a.id })).map((d) => [d.action, d.actor])).toEqual([['contribution.accepted', 'boss']]);
    expect(await pendingContributions(db)).toBe(1);
    expect((await decide(boss, { id: a.id, action: 'undo' })).flash.ok).toBe(true);
    expect(await hours('k1', 1)).toEqual([{ d: 1, o: '09:00', c: '17:00' }]);
  });

  it('un refus se reprend, avec la valeur actuelle de la fiche', async () => {
    const { id } = await send('attribute', { attribut: 'terrasse', valeur: 'yes' });
    await closeContribution(db, id, 'refused', { reason: 'Pas vu' }, true);
    await reopenContribution(db, id);
    expect(await status(id)).toMatchObject({ status: 'review', before: 'no', memberReason: null, decidedAt: null });
    await accept(id);
    await expect(reopenContribution(db, id)).rejects.toThrow(/refus ou un doublon/);
  });

  it('corrige une date particulière, et compare jour par jour', async () => {
    const day = new Date(Date.now() + 5 * 86_400_000).toISOString().slice(0, 10);
    const { id } = await submitContribution(db, 'u1', { cafeId: 'k1', clientKey: 'exception-01', payload: readPayload('exception', form({ date: day, etat: 'closed' })) }, io);
    await acceptContribution(db, env.MEDIA, id, { ...SRC, value: '{"closed":false,"opens":"10:00","closes":"12:00"}' }, true);
    expect((await db.select().from(s.openingExceptions).get())).toMatchObject({ date: day, closed: false, opens: '10:00' });
    expect(compare({ kind: 'hours', days: { 1: [{ opens: '08:00', closes: '12:00' }], 6: [] } }, '[[1,"09:00","17:00"]]')).toEqual([{ label: 'mardi', before: '09:00-17:00', after: '08:00-12:00' }, { label: 'dimanche', before: 'fermé', after: 'fermé' }]);
  });

  it('filtre par ville, y compris pour un nouveau café', async () => {
    await send('other', { texte: 'La porte est bleue' });
    await send('new_place', { nom: 'Neuf', ville: 'Namur', adresse: 'Rue Haute 1' }, { cafe: null });
    expect((await listContributions(db, { city: 'Liège' })).map((r) => r.type)).toEqual(['other']);
    expect((await listContributions(db, { city: 'namur' })).map((r) => r.type)).toEqual(['new_place']);
    expect(await closeTwins(db, 'absent', [], 'refused', 'x', 'boss')).toBe(0);
  });
});
