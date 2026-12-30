// Données de démonstration de l'Accueil : les mêmes villes, les mêmes membres et le même instant pour le site et pour l'iPhone (simulateur pointé sur ce serveur local).
// Base locale seulement, fabriquée par scripts/e2e-prepare.ts : refuse toute base où vit un compte qui n'est pas de test. Rien n'est lu ni écrit en production.
//   npx tsx scripts/demo-accueil.ts            # met la démonstration en place (se relance sans dommage)
//   npx tsx scripts/demo-accueil.ts --photos   # en plus, les vraies photos des cafés de Liège, relues sur le site public (GET, une taille par largeur)
//   npx tsx scripts/demo-accueil.ts --retour   # rend la base aux tests de navigateur
// L'instant commun est le mardi 22/12/2026 à 11 h, heure de Liège : cookie `wc_maintenant=2026-12-22T10:00:00Z` (serveur de dev seulement).
//
//   état                     compte (.wrangler/e2e.env)   adresse
//   invité                   aucun                        /fr/?ville=liege | namur | maastricht | port-exemple
//   nouveau membre           YEAR_EMPTY_COOKIE            /fr/
//   habituée, « Camille »    DHAB_COOKIE                  /fr/   (Comme d'hab ?, Un peu différent, Surprends-moi)
//   visite d'il y a 24 min   CAISSE_COOKIE                /fr/   (Dans ton carnet)
//   bon qui finit            BONS_COOKIE                  /fr/?ville=namur   (un café inventé : jamais une offre inventée chez un vrai café)
import { and, eq, inArray, like, notLike } from 'drizzle-orm';
import { readFileSync } from 'node:fs';
import sharp from 'sharp';
import { getDb, type Db } from '../src/db/client';
import { cafeMedia, cafes, cities, collectionItems, collections, countries, favorites, offers, openingHours, redemptions, selections, user, visits } from '../src/db/schema';
import { PHOTO_WIDTHS, variantKey } from '../src/domain/cafes';
import { connect } from './ops/_cli';

export const INSTANT = new Date('2026-12-22T10:00:00Z');
const H = 36e5, J = 24 * H, SITE = 'https://wheres.coffee';
// Des noms qui se disent inventés, sans mention de test dans l'image. Les noms des tests reviennent avec --retour.
const NOMS: Record<string, [demo: string, test: string]> = {
  'quai-test': ['Le Confluent inventé', 'Café du Quai (test)'], 'grognon-test': ['Torréfaction Exemple', 'Le Petit Grognon (test)'],
  'lices-test': ['Petit Comptoir modèle', 'Comptoir des Lices (test)'], 'jambes-test': ['Atelier du Moulin fictif', 'Un nom de café vraiment très long pour voir (test)'],
  'wyck-test': ['Koffie Voorbeeld', 'Wyck Koffie (test)'], 'centrum-test': ['De Verzonnen Kop', 'Centrum Koffie (test)'],
};
// Une ville posée en mer, dans un autre fuseau : à 11 h à Liège, il y est 5 h du matin et tout est fermé.
const PORT = { id: 'demo-port', slug: 'port-exemple', nameFr: 'Port-Exemple', lat: 40.2, lon: -72.5, timezone: 'America/New_York' };
const PORT_CAFES = [['demo-phare', 'Phare Imaginaire', 'Bord de l’eau', ['terrasse', 'patisserie']], ['demo-dock', 'Dock Fictif', 'Centre', ['specialty']], ['demo-ponton', 'Le Ponton modèle', 'Bord de l’eau', ['patisserie', 'matcha']]] as const;
const DESSINS = [['20-cups', '#F3A5BC'], ['18-latte', '#F5C232'], ['05-coffee-break', '#EC4C2F'], ['29-grind', '#F3A5BC'], ['06-favorite', '#F5C232'], ['21-cycling', '#F3A5BC'], ['04-nearby', '#EC4C2F']] as const;

const demonter = async (db: Db) => {
  await db.delete(redemptions).where(like(redemptions.id, 'demo-%'));
  await db.delete(offers).where(like(offers.id, 'demo-%'));
  await db.delete(selections).where(like(selections.id, 'demo-%'));
  await db.delete(visits).where(like(visits.id, 'demo-%'));
  const port = (await db.select({ id: cafes.id }).from(cafes).where(eq(cafes.cityId, PORT.id))).map((c) => c.id);
  if (port.length) {
    await db.delete(collectionItems).where(inArray(collectionItems.cafeId, port));
    await db.delete(cafeMedia).where(inArray(cafeMedia.cafeId, port));
    await db.delete(openingHours).where(inArray(openingHours.cafeId, port));
    await db.delete(cafes).where(eq(cafes.cityId, PORT.id));
  }
  await db.delete(collections).where(eq(collections.cityId, PORT.id));
  await db.delete(cities).where(eq(cities.id, PORT.id));
  await db.delete(countries).where(eq(countries.id, 'demo-pays'));
  await db.update(cities).set({ status: 'draft' }).where(like(cities.id, 'test-%'));
  for (const [id, [, test]] of Object.entries(NOMS)) await db.update(cafes).set({ name: test }).where(eq(cafes.id, id));
  await db.update(user).set({ name: '' }).where(eq(user.id, 'e2e-dhab'));
  await db.delete(favorites).where(eq(favorites.userId, 'e2e-dhab'));
};

const monter = async (db: Db) => {
  const n = INSTANT, at = (ms: number) => new Date(+n + ms), jour = (d: Date) => d.toISOString().slice(0, 10);
  const liege = await db.select({ id: cafes.id, slug: cafes.slug, cityId: cafes.cityId, tags: cafes.tags }).from(cafes).innerJoin(cities, eq(cities.id, cafes.cityId)).where(and(eq(cities.slug, 'liege'), eq(cafes.status, 'published'))).orderBy(cafes.slug);
  const grain = liege.find((c) => c.slug === 'grain-liege')!;
  await db.update(cities).set({ status: 'published' }).where(like(cities.id, 'test-%'));
  for (const [id, [demo]] of Object.entries(NOMS)) await db.update(cafes).set({ name: demo }).where(eq(cafes.id, id));
  await db.insert(countries).values({ id: 'demo-pays', slug: 'pays-exemple', nameFr: 'Pays-Exemple', currency: 'EUR', status: 'published' });
  await db.insert(cities).values({ ...PORT, countryId: 'demo-pays', status: 'published', introFr: 'Une ville inventée, pour la démonstration.', updatedAt: n });
  await db.insert(collections).values({ id: 'demo-port-ref', slug: 'port-exemple-reference', kind: 'city_reference', cityId: PORT.id, version: 1, titleFr: PORT.nameFr });
  for (const [i, [id, name, quartier, tags]] of PORT_CAFES.entries()) {
    await db.insert(cafes).values({ id, cityId: PORT.id, slug: id, name, address: `Rue Inventée ${i + 1}`, quartier, tags: [...tags], lat: PORT.lat + i * 0.0011, lon: PORT.lon + i * 0.0013, status: 'published', verifiedAt: n, createdAt: n, updatedAt: n });
    await db.insert(collectionItems).values({ collectionId: 'demo-port-ref', version: 1, cafeId: id });
    await db.insert(cafeMedia).values({ id: `m-${id}`, cafeId: id, r2Key: `cafes/${id}/1.webp`, altFr: 'Dessin de démonstration', sourceUrl: SITE, author: "Where's Coffee?", platform: 'demo', retrievedAt: new Date(), position: 1 });
    await db.insert(openingHours).values([0, 1, 2, 3, 4, 5, 6].map((weekday) => ({ cafeId: id, weekday, opens: '08:00', closes: '18:00', source: 'demo', verifiedAt: n })));
  }
  await db.update(user).set({ name: 'Camille' }).where(eq(user.id, 'e2e-dhab'));
  await db.insert(favorites).values({ userId: 'e2e-dhab', cafeId: grain.id, createdAt: n }).onConflictDoNothing();
  await db.insert(visits).values({ id: 'demo-carnet', userId: 'e2e-caisse', cafeId: grain.id, visitedOn: jour(n), confirmation: 'confirmed', confirmedAt: at(-24 * 6e4), createdAt: at(-24 * 6e4) });
  await db.insert(offers).values({ id: 'demo-offre', cafeId: 'quai-test', title: 'Un biscuit offert', description: 'Offre de démonstration.', cost: 100, stock: 1 });
  await db.insert(redemptions).values({ id: 'demo-bon', offerId: 'demo-offre', userId: 'e2e-bons', code: 'DEMO-DEMO', createdAt: at(-3 * J), title: 'Un biscuit offert', expiresAt: at(4 * J) });
  const gateaux = liege.filter((c) => c.tags.includes('patisserie') && c.id !== grain.id).slice(0, 2).map((c) => c.id), base = { cityId: grain.cityId, theme: 'patisseries', excluded: [], createdBy: 'e2e-chef', createdAt: n, updatedAt: n };
  await db.insert(selections).values([
    { ...base, id: 'demo-une', title: 'Une part de tarte', intro: 'Le café, et de quoi l’accompagner.', pinned: gateaux, status: 'published', startsAt: at(-J), endsAt: at(5 * J), featured: false },
    { ...base, id: 'demo-programmee', title: 'Goûter du dimanche', pinned: gateaux, status: 'published', startsAt: at(19 * J), endsAt: at(26 * J), featured: true },
    { ...base, id: 'demo-brouillon', title: 'Fournées du matin', pinned: [], status: 'draft' },
  ]);
};

/** Un dessin de la marque tient la place des photos qu'on n'a pas : jamais la photo d'un vrai café sous un nom inventé. */
const dessins = () => Promise.all(DESSINS.map(async ([nom, fond]) => {
  const m = await sharp(readFileSync(`public/brand/mascots/${nom}.svg`), { density: 300 }).resize(760, 760, { fit: 'inside' }).png().toBuffer();
  const papier = Buffer.from(`<svg xmlns="http://www.w3.org/2000/svg" width="1080" height="1350"><defs><pattern id="p" width="36" height="36" patternUnits="userSpaceOnUse"><circle cx="9" cy="9" r="4" fill="#F5EDDA" opacity=".45"/></pattern></defs><rect width="100%" height="100%" fill="${fond}"/><rect width="100%" height="100%" fill="url(#p)"/><rect y="1010" width="100%" height="340" fill="#F5EDDA"/></svg>`);
  return sharp(papier).composite([{ input: m, left: 160, top: 330 }]).webp({ quality: 88 }).toBuffer();
}));
const images = async (db: Db, media: Env['MEDIA'], vraies: boolean) => {
  const rows = await db.select({ key: cafeMedia.r2Key, ville: cities.slug, pos: cafeMedia.position }).from(cafeMedia).innerJoin(cafes, eq(cafes.id, cafeMedia.cafeId)).innerJoin(cities, eq(cities.id, cafes.cityId)).orderBy(cafes.slug);
  const art = await dessins();
  let vues = 0, manque = 0;
  const lire = async (key: string) => { const r = await fetch(`${SITE}/media/${key}`).catch(() => null); return r?.ok ? Buffer.from(await r.arrayBuffer()) : null; };
  const une = async ({ key, ville }: (typeof rows)[number], i: number) => {
    const vraie = vraies && ville === 'liege', b = (vraie && await lire(key)) || (vraie ? null : art[i % art.length]);
    if (!b) return void manque++;
    vues++;
    // L'adresse d'une photo porte sa date : sans la changer, l'ancien dessin sortirait du cache.
    if (ville !== 'liege') await db.update(cafeMedia).set({ retrievedAt: new Date() }).where(eq(cafeMedia.r2Key, key));
    await media.put(key, b, { httpMetadata: { contentType: 'image/webp' } });
    for (const w of PHOTO_WIDTHS) await media.put(variantKey(key, w), await sharp(b).resize(w).webp().toBuffer(), { httpMetadata: { contentType: 'image/webp' } });
  };
  // Sans --photos, les photos déjà en place à Liège restent : seules les villes inventées reçoivent un dessin.
  const file = rows.filter((r) => r.ville !== 'liege' || (vraies && r.pos === 1)).entries().toArray();
  await Promise.all([0, 1, 2, 3].map(async () => { for (let x; (x = file.shift());) await une(x[1], x[0]); }));
  return { vues, manque };
};

const { env, dispose } = await connect('dev');
const db = getDb(env), vrais = await db.select({ id: user.id }).from(user).where(notLike(user.email, '%@example.test')).limit(1);
try {
  if (vrais.length) throw new Error('Un compte qui n’est pas de test vit dans cette base : lancer ce script dans une copie neuve du dépôt, après scripts/e2e-prepare.ts.');
  await demonter(db);
  if (process.argv.includes('--retour')) console.log('Base rendue aux tests.');
  else {
    await monter(db);
    const { vues, manque } = await images(db, env.MEDIA, process.argv.includes('--photos'));
    console.log(`Démonstration en place, à regarder le mardi 22/12/2026 à 11 h (wc_maintenant=${INSTANT.toISOString()}). ${vues} images${manque ? `, ${manque} photos introuvables, l’aplat reste` : ''}.`);
  }
} finally { await dispose(); }
