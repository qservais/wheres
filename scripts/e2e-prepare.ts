// Environnement neuf pour les tests de navigateur (CI, ou copie locale jetable) : secrets tirés au hasard, base locale migrée et remplie par
// le guide, photos de remplacement, des offres, des membres et une rédaction fictifs, déjà connectés. N'écrit que dans .dev.vars et .wrangler/ de CE dossier ; aucune
// donnée de production, aucun e-mail. Refuse de tourner si .dev.vars existe : ce serait un vrai poste de travail.
//   npx tsx scripts/e2e-prepare.ts      # PASSPORT_COOKIE, REVEAL_COOKIE, YEAR_EMPTY_COOKIE et ADMIN_COOKIE vont dans $GITHUB_ENV, sinon dans .wrangler/e2e.env
import { execFileSync } from 'node:child_process';
import { createHmac, randomBytes } from 'node:crypto';
import { appendFileSync, existsSync, writeFileSync } from 'node:fs';
import { eq } from 'drizzle-orm';
import sharp from 'sharp';
import { getPlatformProxy } from 'wrangler';
import { getDb } from '../src/db/client';
import { cafeMedia, cafes, cities, countries, favorites, offers, redemptions, session, stickerPurchases, user, visits, woffeeLedger } from '../src/db/schema';
import { bonDates } from '../src/lib/offers';
import { ogKey, openings, PHOTO_WIDTHS, variantKey } from '../src/domain/cafes';
import { evaluateSecrets, markSecretsSeen } from '../src/domain/secret-stickers';
import { appliquer, createOffer, publishCafe, setCafeStatus } from './ops/ops';
import { villesDeTest } from './villes-test';

if (existsSync('.dev.vars')) throw new Error('.dev.vars existe déjà : lancer ce script dans une copie neuve du dépôt.');
const secret = randomBytes(32).toString('hex');
writeFileSync('.dev.vars', `BETTER_AUTH_SECRET=${secret}\nLIKE_SALT=${randomBytes(16).toString('hex')}\nPUBLIC_GOOGLE_MAPS_BROWSER_KEY=fausse-cle\n`);

const wrangler = (...args: string[]) => execFileSync('npx', ['wrangler', 'd1', ...args], { stdio: ['ignore', 'ignore', 'inherit'], env: { ...process.env, CI: '1', WRANGLER_HIDE_BANNER: 'true' } });
wrangler('migrations', 'apply', 'DB', '--local');
for (const f of ['liege', 'liege-osm-import', 'liege-osm-drafts', 'liege-tripadvisor-extras']) wrangler('execute', 'DB', '--local', '--file', `migrations/seed/${f}.sql`);

const { env, dispose } = await getPlatformProxy<Env>();
const db = getDb(env);
const now = new Date(), day = (n: number) => new Date(+now - n * 86_400_000).toISOString().slice(0, 10);

// Décisions prises en base depuis l'import, rejouées par les commandes d'exploitation : le guide de test ressemble au guide en ligne.
for (const c of ['slow-now', 'le-peristyle', 'mapa']) await publishCafe(db, c);
for (const c of ['le-mog-coffee', 'eggs-belle-ile', 'mockamore', 'balio-cafe-hors-chateau', 'bash-o-matcha-studio', 'brunch-de-ginette']) await setCafeStatus(db, c, 'closed');
for (const cafe of ['constantin-cafe-mineurs', 'constantin-cafe-cathedrale']) await appliquer(db, 'cafe enseigne', { cafe, enseigne: 'constantin-cafe', nom: 'Constantin Café' });
for (const cafe of ['get-your-mug-carmes', 'get-your-mug-guillemins']) await appliquer(db, 'cafe enseigne', { cafe, enseigne: 'get-your-mug', nom: 'Get Your Mug' });
for (const cafe of ['les-cafes-meers', 'les-cafes-meers-adalbert']) await appliquer(db, 'cafe enseigne', { cafe, enseigne: 'les-cafes-meers', nom: 'Les cafés Meers' });

const offre = await createOffer(db, { cafe: 'the-coffee-liege-yosh-club', titre: '-5 % sur ta commande', description: 'Offre de test.', prix: '120', stock: '30' });
await db.update(offers).set({ validityDays: null, cooldownDays: null }); // comme l'offre en ligne : créée avant les règles du 25/12/2026
const reglee = await createOffer(db, { cafe: 'grain-liege', titre: 'Un filtre offert', description: 'Offre de test, règles par défaut.', prix: '130', stock: '30' });
// Code comptoir, sans règle ni stock qui s'épuise : bons.spec.ts y prend un bon à chaque passage avant de le déclarer utilisé.
const comptoir = await createOffer(db, { cafe: 'le-peristyle', titre: 'Un cookie offert', description: 'Offre de test, code du comptoir.', prix: '140', stock: '9000' });
await db.update(offers).set({ counterCode: 'COOKIE5', validityDays: null, cooldownDays: null }).where(eq(offers.id, comptoir.id));

// Photos : un aplat aux bonnes dimensions sous chaque clé, pour que les pages aient de vraies images à charger.
const flat = (width: number, height: number) => sharp({ create: { width, height, channels: 3, background: '#d9c7a8' } });
type Fake = [name: (k: string) => string, body: Buffer, contentType: string];
const files: Fake[] = [
  [(k) => k, await flat(1080, 1350).webp().toBuffer(), 'image/webp'],
  ...await Promise.all(PHOTO_WIDTHS.map(async (w): Promise<Fake> => [(k) => variantKey(k, w), await flat(w, Math.round(w * 1.25)).webp().toBuffer(), 'image/webp'])),
  [ogKey, await flat(1200, 630).jpeg().toBuffer(), 'image/jpeg'],
];
for (const { key } of await db.select({ key: cafeMedia.r2Key }).from(cafeMedia)) {
  for (const [name, body, contentType] of files) await env.MEDIA.put(name(key), body, { httpMetadata: { contentType } });
}

// Trois membres : plus de 30 passages (journal en plusieurs tranches), un seul, aucun.
const open = await db.select({ id: cafes.id }).from(cafes).where(eq(cafes.status, 'published')).orderBy(cafes.slug);
for (const [id, name, count] of [['e2e-un', 'PASSPORT_COOKIE', 36], ['e2e-deux', 'REVEAL_COOKIE', 1], ['e2e-trois', 'YEAR_EMPTY_COOKIE', 0], ['e2e-chef', 'ADMIN_COOKIE', 0], ['e2e-bons', 'BONS_COOKIE', 0], ['e2e-caisse', 'CAISSE_COOKIE', 0], ['e2e-dhab', 'DHAB_COOKIE', 0]] as const) {
  await db.insert(user).values({ id, name: '', handle: id === 'e2e-chef' ? 'redaction' : id === 'e2e-bons' ? 'membre-bons' : id === 'e2e-caisse' ? 'membre-caisse' : id === 'e2e-dhab' ? 'membre-dhab' : `membre-${count}`, role: id === 'e2e-chef' ? 'admin' : 'user', email: `${id}@example.test`, emailVerified: true, createdAt: now, updatedAt: now });
  for (let i = 0; i < count; i++) await db.insert(visits).values({ id: `${id}${i}`.replaceAll('-', ''), userId: id, cafeId: open[i % 12].id, visitedOn: day(i * 2 + 1), confirmation: 'declared', createdAt: now,
    notePrivate: id === 'e2e-un' && i === 0 ? 'Un flat white, en terrasse.' : null }); // une note déjà saisie : le ticket la montre avant de la remplacer
  const token = randomBytes(24).toString('hex');
  await db.insert(session).values({ id: `${id}-s`, token, userId: id, expiresAt: new Date(+now + 864e5), createdAt: now, updatedAt: now });
  appendFileSync(process.env.GITHUB_ENV ?? '.wrangler/e2e.env', `${name}=${encodeURIComponent(`${token}.${createHmac('sha256', secret).update(token).digest('base64')}`)}\n`);
}
// « À visiter » du membre des bons : une adresse du guide et une fermée définitivement (statut-ouverture.spec.ts).
const [shut] = await db.select({ id: cafes.id }).from(cafes).where(eq(cafes.slug, 'le-mog-coffee'));
await db.insert(favorites).values([open[0].id, shut.id].map((cafeId) => ({ userId: 'e2e-bons', cafeId, createdAt: now })));
// Un ticket de tampon à quatre gains (?ticket=5000-5000) pour le premier membre.
for (const [reason, ref, amount] of [['visit', 'e2e-ticket', 30], ['badge', 'first-stamp', 50], ['crown', 'e2e-ticket', 20], ['quest', 'e2e-ticket', 20]] as const) {
  await db.insert(woffeeLedger).values({ id: `e2e-${reason}`, userId: 'e2e-un', amount, reason, ref, createdAt: new Date(5000) });
}
// Un sticker de la boutique, un de la série du mois et un de partenaire pour le premier membre (planche, boutique-serie.spec.ts).
await db.insert(stickerPurchases).values(['moka', 'premium-solo', 'partenaire-yosh-club'].map((stickerId) => ({ userId: 'e2e-un', stickerId, createdAt: now })));
// Des bons fictifs, écrits tels quels (ni débit, ni stock, ni sticker) : un à utiliser et un utilisé pour un membre qui a de quoi en reprendre un,
// deux à utiliser pour la rédaction, qui n'a pas un woffee.
await db.insert(woffeeLedger).values({ id: 'e2e-bons-solde', userId: 'e2e-bons', amount: 300, reason: 'quest', ref: 'e2e-bons', createdAt: now });
await db.insert(redemptions).values([
  { id: 'e2ebonactif', offerId: offre.id, userId: 'e2e-bons', code: 'AAAA-2222', createdAt: now },
  { id: 'e2ebonutilise', offerId: offre.id, userId: 'e2e-bons', code: 'BBBB-3333', createdAt: new Date(+now - 5 * 864e5), usedAt: new Date(+now - 864e5) },
  { id: 'e2ebonchef1', offerId: offre.id, userId: 'e2e-chef', code: 'CCCC-4444', createdAt: now },
  { id: 'e2ebonregle', offerId: reglee.id, userId: 'e2e-chef', code: 'EEEE-6666', createdAt: now, usedAt: now, title: reglee.title, ...bonDates(reglee, now) },
  { id: 'e2ebonchef2', offerId: offre.id, userId: 'e2e-chef', code: 'DDDD-5555', createdAt: new Date(+now - 864e5) },
]);
// Un membre à part pour le code comptoir (les autres tests comptent les bons des comptes ci-dessus) : un bon à utiliser, et de quoi en reprendre longtemps.
await db.insert(woffeeLedger).values({ id: 'e2e-caisse-solde', userId: 'e2e-caisse', amount: 90_000, reason: 'quest', ref: 'e2e-caisse', createdAt: now });
await db.insert(redemptions).values({ id: 'e2eboncaisse', offerId: comptoir.id, userId: 'e2e-caisse', code: 'FFFF-7777', createdAt: new Date(+now - 864e5) });
// « Comme d’hab ? » (comme-dhab.spec.ts) : trois mardis de suite dans un café ouvert pour sûr le mardi 22/12/2026 à 11 h, l'heure que le test fige.
const mardi = new Date('2026-12-22T10:00:00Z'), ouvert = await openings(db, mardi);
const habituel = (await db.select({ id: cafes.id, status: cafes.status, timezone: cities.timezone, countrySlug: countries.slug }).from(cafes).innerJoin(cities, eq(cities.id, cafes.cityId)).innerJoin(countries, eq(countries.id, cities.countryId)).where(eq(cafes.status, 'published')).orderBy(cafes.slug)).find((c) => ouvert.status(c).state === 'open')!;
await db.insert(visits).values(['2026-12-01', '2026-12-08', '2026-12-15'].map((visitedOn, i) => ({ id: `e2edhab${i}`, userId: 'e2e-dhab', cafeId: habituel.id, visitedOn, confirmation: 'declared' as const, createdAt: new Date(`${visitedOn}T10:00:00Z`) })));
// Le premier membre a déjà vu ses découvertes : leur annonce ne couvre pas l'écran d'un test pris au hasard.
await evaluateSecrets(db, 'e2e-un');
await markSecretsSeen(db, 'e2e-un');
// Namur et Maastricht de test, en brouillon, après tous les tirages ci-dessus : ceux-ci ne prennent que des cafés de Liège.
await villesDeTest(db, env.MEDIA, now);
await dispose();
