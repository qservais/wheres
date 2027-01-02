// Namur et Maastricht de test : des cafés inventés, pour éprouver l'Accueil à plusieurs villes. Jamais en production : aucune connexion ici,
// scripts/e2e-prepare.ts les écrit dans la base locale qu'il fabrique, en brouillon. Le guide de test reste à une ville, comme en ligne.
// Les publier ou les retirer, dans la base locale seulement :
//   npx wrangler d1 execute DB --local --command "UPDATE cities SET status = 'published' WHERE id LIKE 'test-%'"
//   npx wrangler d1 execute DB --local --command "UPDATE cities SET status = 'draft' WHERE id LIKE 'test-%'"
// « Centre » existe dans les trois villes : c'est voulu. Maastricht n'a que deux adresses : trop peu pour une page de thème.
import sharp from 'sharp';
import type { Db } from '../src/db/client';
import { cafeMedia, cafes, cities, collectionItems, collections, countries, openingHours } from '../src/db/schema';
import { PHOTO_WIDTHS, variantKey } from '../src/domain/cafes';

const GUIDE = {
  'test-namur': [
    ['quai-test', 'Café du Quai (test)', 'Centre', ['patisserie', 'terrasse'], 50.4629, 4.8662], ['grognon-test', 'Le Petit Grognon (test)', 'Centre', ['patisserie', 'specialty'], 50.4611, 4.8689],
    ['lices-test', 'Comptoir des Lices (test)', 'Centre', ['patisserie', 'matcha'], 50.4641, 4.8641], ['jambes-test', 'Un nom de café vraiment très long pour voir (test)', 'Jambes', ['terrasse'], 50.4585, 4.8745],
  ],
  'test-maastricht': [['wyck-test', 'Wyck Koffie (test)', 'Wyck', ['specialty', 'patisserie'], 50.8494, 5.6998], ['centrum-test', 'Centrum Koffie (test)', 'Centre', ['patisserie'], 50.8499, 5.6889]],
} as const;

export async function villesDeTest(db: Db, media: Env['MEDIA'], now: Date) {
  const be = (await db.select().from(countries)).find((c) => c.slug === 'belgique')!;
  await db.insert(countries).values({ id: 'test-nl', slug: 'pays-bas', nameFr: 'Pays-Bas', currency: 'EUR', status: 'published' });
  await db.insert(cities).values([
    { id: 'test-namur', countryId: be.id, slug: 'namur', nameFr: 'Namur', lat: 50.4629, lon: 4.8662, status: 'draft', introFr: 'Ville de test.', updatedAt: now },
    { id: 'test-maastricht', countryId: 'test-nl', slug: 'maastricht', nameFr: 'Maastricht', lat: 50.8497, lon: 5.692, timezone: 'Europe/Amsterdam', status: 'draft', introFr: 'Ville de test.', updatedAt: now },
  ]);
  const flat = async (w: number) => sharp({ create: { width: w, height: Math.round(w * 1.25), channels: 3, background: '#d9c7a8' } }).webp().toBuffer();
  const files = await Promise.all([[null, 1080] as const, ...PHOTO_WIDTHS.map((w) => [w, w] as const)].map(async ([v, w]) => [v, await flat(w)] as const));
  for (const [cityId, list] of Object.entries(GUIDE)) {
    await db.insert(collections).values({ id: `${cityId}-ref`, slug: `${cityId}-reference`, kind: 'city_reference', cityId, version: 1, titleFr: cityId });
    for (const [slug, name, quartier, tags, lat, lon] of list) {
      const key = `cafes/${slug}/1.webp`;
      await db.insert(cafes).values({ id: slug, cityId, slug, name, address: 'Rue de Test 1', quartier, tags: [...tags], lat, lon, status: 'published', verifiedAt: now, createdAt: now, updatedAt: now });
      await db.insert(collectionItems).values({ collectionId: `${cityId}-ref`, version: 1, cafeId: slug });
      await db.insert(cafeMedia).values({ id: `m-${slug}`, cafeId: slug, r2Key: key, altFr: 'Photo de test', sourceUrl: 'https://example.com/', author: 'Test', platform: 'test', retrievedAt: now, position: 1 });
      await db.insert(openingHours).values([0, 1, 2, 3, 4, 5, 6].map((weekday) => ({ cafeId: slug, weekday, opens: '08:00', closes: '18:00', source: 'test', verifiedAt: now })));
      for (const [w, body] of files) await media.put(w ? variantKey(key, w) : key, body, { httpMetadata: { contentType: 'image/webp' } });
    }
  }
}
