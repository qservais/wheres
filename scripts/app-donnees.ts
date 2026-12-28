// De quoi parcourir l'app contre le vrai site en local : un ami, une demande d'ami, un classement, un gérant et sa boîte, des propositions à trier.
// Se lance après scripts/e2e-prepare.ts, dans la même copie jetable : mêmes membres inventés, mêmes sessions (.wrangler/e2e.env), base locale seulement.
// À ne pas lancer avant les tests e2e, qui comptent les passages et les demandes.
//   npx tsx scripts/app-donnees.ts
// Membre : PASSPORT_COOKIE ; son amie : REVEAL_COOKIE ; gérant : CAISSE_COOKIE ; Gestion : ADMIN_COOKIE.
import { eq, inArray } from 'drizzle-orm';
import { getPlatformProxy } from 'wrangler';
import { getDb } from '../src/db/client';
import { businessClaims, businessManagers, cafes, friendships, offers, redemptions, reviews, user, visits } from '../src/db/schema';
import { submitContribution, type Payload } from '../src/domain/contributions';

const { env, dispose } = await getPlatformProxy<Env>();
const db = getDb(env), now = new Date(), day = (n: number) => new Date(+now - n * 864e5);
const [ME, FRIEND, OWNER, ASKER] = ['e2e-un', 'e2e-deux', 'e2e-caisse', 'e2e-dhab'];
const people = await db.select({ id: user.id, handle: user.handle, email: user.email }).from(user);
if (!people.some((p) => p.id === ME) || people.some((p) => !p.email.endsWith('@example.test'))) throw new Error('Lancer d’abord scripts/e2e-prepare.ts, dans une copie jetable du dépôt.');
if (await db.select({ id: friendships.id }).from(friendships).get()) throw new Error('Déjà lancé : repartir d’une copie neuve.');
const handle = (id: string) => people.find((p) => p.id === id)!.handle!;
const cafe = async (slug: string) => (await db.select({ id: cafes.id }).from(cafes).where(eq(cafes.slug, slug)).get())!.id;
const [mine, claimed] = [await cafe('le-peristyle'), await cafe('grain-liege')];

// Profils publics et classement : des visites confirmées, en nombre différent.
await db.update(user).set({ profilePublic: true, rankingOptIn: true }).where(inArray(user.id, [ME, FRIEND, ASKER]));
const open = await db.select({ id: cafes.id }).from(cafes).where(eq(cafes.status, 'published')).orderBy(cafes.slug);
for (const [who, n] of [[ME, 4], [FRIEND, 6], [ASKER, 2]] as const) {
  for (let i = 0; i < n; i++) await db.insert(visits).values({ id: `app${who.replace('-', '')}${i}`, userId: who, cafeId: open[20 + i].id, visitedOn: day(60 + i).toISOString().slice(0, 10), confirmation: 'confirmed', confirmedAt: day(60 + i), createdAt: day(60 + i) });
}
const ask = (id: string, fromId: string, toId: string, acceptedAt: Date | null) => ({ id, fromId, toId, toHandle: handle(toId), createdAt: day(9), acceptedAt });
await db.insert(friendships).values([ask('app-amie', FRIEND, ME, day(8)), ask('app-demande', ASKER, ME, null)]);

// Le gérant du Péristyle : deux avis à lire, un bon à valider au comptoir. Le premier membre demande à gérer Grain.
await db.insert(businessManagers).values({ cafeId: mine, userId: OWNER, grantedAt: day(30) });
await db.insert(businessClaims).values({ id: 'app-gerance', cafeId: claimed, userId: ME, role: 'Gérance', proEmail: 'comptoir@example.test', proofType: 'phone_callback', proofRef: '+32 4 000 00 00', createdAt: day(1) });
await db.insert(reviews).values(([[ME, 'Un filtre très doux, et de la place pour lire.'], [FRIEND, 'Service souriant.']] as const).map(([userId, body], i) => ({ id: `app-avis-${i}`, cafeId: mine, userId, body, createdAt: day(5 + i), updatedAt: day(5 + i) })));
const offer = (await db.select().from(offers).where(eq(offers.cafeId, mine)).get())!;
await db.insert(redemptions).values({ id: 'appbon', offerId: offer.id, userId: FRIEND, code: 'APPB-2345', createdAt: now });

// La file de la Gestion : deux signalements identiques, un nouveau café, un mot libre, et une proposition sur une fiche qui a un gérant.
const send = (userId: string, cafeId: string | null, payload: Payload & { text?: string }, ago: number) => submitContribution(db, userId, { cafeId, clientKey: `app-${userId}-${payload.kind}`, payload, distinct: true },
  { bucket: env.MEDIA, reencode: () => Promise.reject(new Error('aucune photo ici')) }, day(ago));
const monday: Payload = { kind: 'hours', days: { 0: [{ opens: '09:00', closes: '17:00' }] } };
await send(ME, claimed, monday, 4);
await send(FRIEND, claimed, monday, 2);
await send(ME, null, { kind: 'new_place', name: 'Brûlerie Imaginaire', city: 'Liège', address: 'Rue Fictive 9', link: null }, 1);
await send(FRIEND, claimed, { kind: 'other', text: 'La porte est rue de derrière.' }, 1);
await send(ASKER, mine, { kind: 'attribute', attribute: 'terrasse', value: 'yes' }, 0);
await dispose();
