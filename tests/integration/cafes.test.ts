import { env } from 'cloudflare:workers';
import { applyD1Migrations } from 'cloudflare:test';
import { eq } from 'drizzle-orm';
import { beforeAll, describe, expect, it } from 'vitest';
import { getDb } from '../../src/db/client';
import * as schema from '../../src/db/schema';
import { announcedOn, appTimes, enviesFor, getCafe, getCity, listPublishedCafes, openingTimes, openings, pickRandomUnvisited } from '../../src/domain/cafes';
import { jsonLdCafe } from '../../src/lib/seo';
import { GET as listCafes } from '../../src/pages/api/cafes.json';

const db = getDb(env);
const now = new Date('2026-12-20T12:00:00Z');

beforeAll(async () => {
  await applyD1Migrations(env.DB, env.TEST_MIGRATIONS);
  await db.insert(schema.countries).values({ id: 'be', slug: 'belgique', nameFr: 'Belgique', currency: 'EUR', status: 'published' });
  await db.insert(schema.cities).values({ id: 'lg', countryId: 'be', slug: 'liege', nameFr: 'Liège', lat: 50.63, lon: 5.57, status: 'published', updatedAt: now });
  const base = { cityId: 'lg', lat: 50.64, lon: 5.57, createdAt: now, updatedAt: now, verifiedAt: now };
  await db.insert(schema.cafes).values([
    { ...base, id: 'a', slug: 'cafe-a', name: 'Café Élan', address: 'Rue Féronstrée 1', status: 'published', tags: ['brunch', 'specialty'] },
    { ...base, id: 'b', slug: 'cafe-b', name: 'Bar B', address: 'Place du Marché 2', status: 'published', tags: ['specialty'], verifiedAt: null },
    { ...base, id: 'c', slug: 'cafe-c', name: 'Draft C', address: 'Rue C', status: 'draft', tags: ['brunch'] },
    { ...base, id: 'd', slug: 'cafe-d', name: 'Verif D', address: 'Rue D', status: 'to_verify', tags: ['brunch'] },
    { ...base, id: 'e', slug: 'cafe-e', name: 'Pause E', address: 'Rue E', status: 'temp_closed', tags: ['brunch'] },
    { ...base, id: 'f', slug: 'cafe-f', name: 'Fermé F', address: 'Rue F', status: 'closed', tags: ['brunch'] },
  ]);
  await db.insert(schema.openingHours).values({ cafeId: 'a', weekday: 0, opens: '08:00', closes: '18:00', source: 'https://x.test', verifiedAt: now });
  await db.insert(schema.cafeMedia).values([
    { id: 'm1', cafeId: 'a', r2Key: 'cafes/a/1.webp', sourceUrl: 'https://x.test', author: 'X', platform: 'site officiel', retrievedAt: now, status: 'removed', position: 1 },
    { id: 'm2', cafeId: 'a', r2Key: 'cafes/a/2.webp', sourceUrl: 'https://x.test', author: 'X', platform: 'site officiel', retrievedAt: now, position: 2 },
  ]);
});

describe('appTimes : ce que l’app reçoit (#144)', () => {
  const h = (weekday: number) => ({ weekday, opens: '08:00', closes: '18:00' }), veille = new Date('2026-12-24T10:00:00Z');
  const sans = (date: string) => ({ date, closed: true, opens: null, closes: null, unconfirmed: true });
  it('férié sans annonce, un jour d’ouverture habituelle : date sans ouverture, année suivante comprise', () => {
    expect(appTimes({ hours: [h(4)], exceptions: [] }, veille).exceptions).toEqual([sans('2026-12-25'), sans('2027-01-01')]); // deux vendredis
  });
  it('jour habituel, jour de repos, annonce du café : rien n’est ajouté', () => {
    expect(appTimes({ hours: [h(0)], exceptions: [] }, veille).exceptions).toEqual([]);
    const deux = [{ date: '2026-12-25', closed: false, opens: '09:00', closes: '12:00' }, { date: '2026-12-25', closed: false, opens: '14:00', closes: '17:00' }];
    expect(appTimes({ hours: [h(4)], exceptions: deux }, veille).exceptions).toEqual([...deux, sans('2027-01-01')]);
    expect(appTimes({ hours: [], exceptions: [] }, veille)).toEqual({ hours: [], exceptions: [] });
  });
  it('la nuit qui suit le férié le reçoit encore ; au-delà de 30 jours, pas encore', () => {
    expect(appTimes({ hours: [h(4)], exceptions: [] }, new Date('2026-12-26T23:30:00Z')).exceptions[0]).toEqual(sans('2026-12-25'));
    expect(appTimes({ hours: [h(4)], exceptions: [] }, new Date('2026-11-20T10:00:00Z')).exceptions).toEqual([]);
    const dates = (now: string) => appTimes({ hours: [h(4)], exceptions: [] }, new Date(now)).exceptions.map((e) => e.date);
    expect(dates('2026-12-27T23:59:00Z')).toEqual(['2026-12-25', '2027-01-01']); // J-2 compris
    expect(dates('2026-12-28T00:00:00Z')).toEqual(['2027-01-01']);
    expect(dates('2026-11-25T00:00:00Z')).toEqual(['2026-12-25']); // J+30 compris
    expect(dates('2026-11-24T23:59:00Z')).toEqual([]);
  });
});

describe('openingTimes', () => {
  it('horaires par café ; exceptions approuvées seulement, dès la veille', async () => {
    const ex = { cafeId: 'b', closed: true, source: 'https://x.test' };
    await db.insert(schema.openingExceptions).values([
      { ...ex, id: 'x1', date: '2026-12-25', status: 'approved' },
      { ...ex, id: 'x2', date: '2026-12-26', status: 'pending' },
      { ...ex, id: 'x3', date: '2026-12-19', status: 'approved' },
      { ...ex, id: 'x4', date: '2026-12-01', status: 'approved' },
    ]);
    const times = await openingTimes(db, now);
    expect(times('a')).toEqual({ hours: [{ weekday: 0, opens: '08:00', closes: '18:00' }], exceptions: [] });
    expect(times('b').exceptions.map((e) => e.date).sort()).toEqual(['2026-12-19', '2026-12-25']);
    await db.delete(schema.openingExceptions);
  });
});

describe('openings', () => {
  const at = (d: string) => new Date(`${d}T09:00:00Z`);
  it('suit les horaires du jour de Bruxelles ; une exception approuvée l’emporte', async () => {
    const tags = async (now: Date) => (await openings(db, now)).tags({ id: 'a', status: 'published', tags: ['brunch'], timezone: 'Europe/Brussels', countrySlug: 'belgique' });
    const ids = async (d: string) => ((await tags(at(d))).includes('ouvert') ? ['a'] : []);
    expect(await ids('2026-12-21')).toContain('a'); // lundi
    expect(await ids('2026-12-22')).not.toContain('a');
    const ex = { cafeId: 'a', source: 'https://x.test' };
    await db.insert(schema.openingExceptions).values([
      { ...ex, id: 'o1', date: '2026-12-21', closed: true, status: 'approved' },
      { ...ex, id: 'o2', date: '2026-12-22', closed: false, opens: '09:00', closes: '12:00', status: 'approved' },
      { ...ex, id: 'o3', date: '2026-12-28', closed: true, status: 'pending' },
    ]);
    expect(await ids('2026-12-21')).not.toContain('a');
    expect(await ids('2026-12-22')).toContain('a');
    expect(await ids('2026-12-28')).toContain('a');
    await db.delete(schema.openingExceptions);
    // 23 h 30 UTC le dimanche : déjà lundi à Bruxelles.
    expect(await tags(new Date('2026-12-20T23:30:00Z'))).toEqual(['brunch', 'ouvert']);
    expect(await tags(at('2026-12-21'))).toEqual(['brunch', 'ouvert', 'maintenant']);
    expect(await tags(at('2026-12-20'))).toEqual(['brunch', 'demain']); // dimanche : il ouvre demain, ce que « Voir demain » filtre
  });
  it('un café fermé temporairement ne passe jamais pour ouvert', async () => {
    const o = await openings(db, at('2026-12-21')), c = { id: 'a', status: 'temp_closed' as const, tags: ['brunch'], timezone: 'Europe/Brussels', countrySlug: 'belgique' };
    expect(o.tags(c)).toEqual(['brunch']);
    expect(o.times(c)).toBeNull();
    expect(o.status(c)).toEqual({ state: 'closed', text: 'Temporairement fermé' });
  });
});

describe('listPublishedCafes', () => {
  it('exclut draft, to_verify et closed', async () => {
    const slugs = (await listPublishedCafes(db, { citySlug: 'liege' })).map((c) => c.slug);
    expect(slugs.sort()).toEqual(['cafe-a', 'cafe-b', 'cafe-e']);
  });
  it("le filtre tags:['brunch'] ne garde que les cafés tagués", async () => {
    const r = await listPublishedCafes(db, { citySlug: 'liege', tags: ['brunch'] });
    expect(r.map((c) => c.slug).sort()).toEqual(['cafe-a', 'cafe-e']);
  });
  it('q cherche dans le nom et l’adresse sans tenir compte des accents', async () => {
    expect((await listPublishedCafes(db, { q: 'elan' })).map((c) => c.slug)).toEqual(['cafe-a']);
    expect((await listPublishedCafes(db, { q: 'MARCHE' })).map((c) => c.slug)).toEqual(['cafe-b']);
  });
  it('photo : seule une photo active est utilisée, toConfirm suit verified_at', async () => {
    const [a, b] = await listPublishedCafes(db, { q: 'e', citySlug: 'liege' }).then((l) => [l.find((c) => c.id === 'a')!, l.find((c) => c.id === 'b')!]);
    expect(a.photo?.key).toBe('cafes/a/2.webp');
    expect(a.toConfirm).toBe(false);
    expect(b.toConfirm).toBe(true);
  });
});

describe('getCafe / getCity', () => {
  it('renvoie published, temp_closed et closed ; null pour draft et to_verify', async () => {
    for (const s of ['cafe-a', 'cafe-e', 'cafe-f']) expect(await getCafe(db, 'liege', s)).not.toBeNull();
    for (const s of ['cafe-c', 'cafe-d', 'inconnu']) expect(await getCafe(db, 'liege', s)).toBeNull();
  });
  it('détail : horaires, téléphone null conservé, pas de place ID non confirmé', async () => {
    const c = (await getCafe(db, 'liege', 'cafe-a'))!;
    expect(c.hours).toEqual([{ weekday: 0, opens: '08:00', closes: '18:00' }]);
    expect(c.phone).toBeNull();
    expect(c.placeId).toBeNull();
  });
  it('getCity ne renvoie que des villes publiées du bon pays', async () => {
    expect((await getCity(db, 'belgique', 'liege'))?.nameFr).toBe('Liège');
    expect(await getCity(db, 'pays-bas', 'liege')).toBeNull();
  });
});

describe('envies, hasard et JSON-LD', () => {
  it('une envie n’apparaît qu’à partir de 3 cafés', async () => {
    const list = await listPublishedCafes(db, { citySlug: 'liege' });
    expect(enviesFor(list).map((e) => e.tag)).toEqual([]); // specialty : 2, brunch : 2
    const many = [...list, ...list].map((c, i) => ({ ...c, id: `${c.id}${i}` }));
    expect(enviesFor(many).map((e) => e.tag)).toContain('specialty');
  });
  it('un café au hasard : parmi les non visités, null si tout est visité', () => {
    const l = [{ id: 'a' }, { id: 'b' }, { id: 'c' }];
    for (let i = 0; i < 20; i++) expect(pickRandomUnvisited(l, new Set(['a', 'b']))?.id).toBe('c');
    expect(pickRandomUnvisited(l, new Set(['a', 'b', 'c']))).toBeNull();
  });
  it('jsonLdCafe : nos champs non nuls uniquement, jamais d’aggregateRating', async () => {
    const c = (await getCafe(db, 'liege', 'cafe-a'))!;
    const ld = jsonLdCafe({ ...c, path: '/fr/belgique/liege/cafe-a/' });
    const s = JSON.stringify(ld);
    expect(ld['@type']).toBe('CafeOrCoffeeShop');
    expect(s).not.toMatch(/aggregateRating|review|google/i);
    expect(s).not.toContain('telephone');
    expect(s).not.toContain('null');
    // Sans équipement ni carte en base : aucune des deux clés. Les attributs (brunch, spécialité) ne sont ni une cuisine ni un équipement.
    expect(ld['@id']).toBe('https://wheres.coffee/fr/belgique/liege/cafe-a/#cafe');
    expect(s).not.toMatch(/servesCuisine|amenityFeature|hasMenu/);
  });
  it('jours particuliers : getCafe et le JSON-LD partent de la même exception approuvée, sans source privée ni incertitude', async () => {
    const ex = { cafeId: 'a', status: 'approved' as const, source: 'https://www.instagram.com/p/annonce/' };
    await db.insert(schema.openingExceptions).values([
      { ...ex, id: 's1', date: '2099-12-25', closed: true },
      { ...ex, id: 's2', date: '2099-12-26', closed: false, opens: '09:00', closes: '12:00', source: 'https://wheres.coffee/fr/methode/' },
      { ...ex, id: 's3', date: '2099-12-26', closed: false, opens: '14:00', closes: '17:00', source: 'owner' },
      { ...ex, id: 's6', date: '2099-12-29', closed: true, source: 'http://x.test/preuve' },
      { ...ex, id: 's4', date: '2099-12-27', closed: false }, // heures non précisées : ni ouvert, ni fermé
      { ...ex, id: 's5', date: '2099-12-28', closed: true, status: 'pending' },
    ]);
    const c = (await getCafe(db, 'liege', 'cafe-a'))!;
    expect(c.exceptions.map((e) => [e.date, e.source])).toEqual([['2099-12-25', ex.source], ['2099-12-26', null], ['2099-12-26', null], ['2099-12-27', ex.source], ['2099-12-29', null]]);
    // La page « ouverts aujourd'hui » lit la même preuve, pour toute la ville en une requête : ni source privée, ni exception en attente.
    expect([...(await announcedOn(db, '2099-12-25'))]).toEqual([['a', ex.source]]);
    for (const d of ['2099-12-26', '2099-12-28', '2099-12-29']) expect((await announcedOn(db, d)).size, d).toBe(0);
    const ld = jsonLdCafe({ ...c, path: '/x/' }) as Record<string, unknown>;
    expect(ld.specialOpeningHoursSpecification).toEqual([
      { '@type': 'OpeningHoursSpecification', validFrom: '2099-12-25', validThrough: '2099-12-25', opens: '00:00', closes: '00:00' },
      { '@type': 'OpeningHoursSpecification', validFrom: '2099-12-26', validThrough: '2099-12-26', opens: '09:00', closes: '12:00' },
      { '@type': 'OpeningHoursSpecification', validFrom: '2099-12-26', validThrough: '2099-12-26', opens: '14:00', closes: '17:00' },
      { '@type': 'OpeningHoursSpecification', validFrom: '2099-12-29', validThrough: '2099-12-29', opens: '00:00', closes: '00:00' },
    ]);
    expect((ld.openingHoursSpecification as unknown[]).length).toBe(c.hours.length); // la semaine habituelle reste
    expect(JSON.stringify(ld)).not.toMatch(/instagram\.com\/p|owner|x\\.test|2099-12-2[78]/);
    expect(jsonLdCafe({ ...c, path: '/x/', status: 'closed' })).not.toHaveProperty('specialOpeningHoursSpecification');
    await db.delete(schema.openingExceptions);
    expect(jsonLdCafe({ ...(await getCafe(db, 'liege', 'cafe-a'))!, path: '/x/' })).not.toHaveProperty('specialOpeningHoursSpecification');
  });
  it('jsonLdCafe : équipements depuis les tags, avec le libellé de la fiche, et carte quand elle existe', async () => {
    const c = (await getCafe(db, 'liege', 'cafe-a'))!;
    const ld = jsonLdCafe({ ...c, path: '/x/', tags: ['specialty', 'terrasse', 'teletravail', 'chiens'], menu: { source_url: 'https://x.test/carte' } }) as Record<string, unknown>;
    expect(ld.amenityFeature).toEqual(['Terrasse', 'Wi-Fi annoncé', 'Chiens admis'].map((name) => ({ '@type': 'LocationFeatureSpecification', name, value: true })));
    expect(ld.hasMenu).toBe('https://x.test/carte');
  });
});

describe('GET /api/cafes.json : le point focal d’une photo (contrat mobile)', () => {
  const photoOf = async (slug: string) => {
    const res = await listCafes({ url: new URL('https://wheres.coffee/api/cafes.json') } as never);
    return ((await res.json()) as { v: number; cafes: { slug: string; photo: { url: string; thumb: string; focal: { x: number; y: number } | null } | null }[] }).cafes.find((c) => c.slug === slug)!.photo;
  };
  it('sans point posé : `focal` est null, jamais absent ; une fois posé, il sort tel quel, de 0 à 1', async () => {
    expect(await photoOf('cafe-a')).toMatchObject({ thumb: expect.stringContaining('cafes/a/2.w320.webp'), focal: null });
    await db.update(schema.cafeMedia).set({ focalX: 0.25, focalY: 0 }).where(eq(schema.cafeMedia.id, 'm2'));
    try {
      expect((await photoOf('cafe-a'))!.focal).toEqual({ x: 0.25, y: 0 });
    } finally {
      await db.update(schema.cafeMedia).set({ focalX: null, focalY: null }).where(eq(schema.cafeMedia.id, 'm2'));
    }
    expect(await photoOf('cafe-b')).toBeNull();
  });
});
