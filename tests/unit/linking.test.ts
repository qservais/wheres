import { describe, expect, it } from 'vitest';
import { buildGraph, cafeLinks, graphJson, nearbyOf, sameSpiritOf, type LinkRow } from '../../src/lib/linking';

const T = new Date('2026-12-01T00:00:00Z');
const row = (id: string, lat: number, tags: string[] = [], extra: Partial<LinkRow> = {}): LinkRow => ({
  id, slug: `cafe-${id}`, name: `Café ${id}`, address: `Rue ${id}`, postalCode: '4000', quartier: 'Centre',
  lat, lon: 5.57, tags, specialties: [], status: 'published', editorialFr: `Le café ${id}. Deuxième phrase.`,
  updatedAt: T, citySlug: 'liege', cityName: 'Liège', cityUpdatedAt: T, countrySlug: 'belgique', countryName: 'Belgique',
  ...extra,
});

describe('cafés voisins', () => {
  it('renvoie les 3 plus proches, du plus près au plus loin, sans le café lui-même', () => {
    const all = [row('a', 50.600), row('b', 50.604), row('c', 50.601), row('d', 50.620), row('e', 50.602)];
    expect(nearbyOf(all[0], all).map((x) => x.cafe.id)).toEqual(['c', 'e', 'b']);
    expect(nearbyOf(all[0], all)[0].meters).toBeGreaterThan(100);
  });
});

describe('envies partagées', () => {
  it('classe par nombre d’envies communes puis par distance, et ignore les tags hors envie', () => {
    const me = row('a', 50.6, ['brunch', 'specialty', 'chiens']);
    const all = [me,
      row('b', 50.601, ['brunch']), row('c', 50.650, ['brunch', 'specialty']),
      row('d', 50.602, ['chiens']), row('e', 50.603, ['matcha'])];
    const r = sameSpiritOf(me, all);
    expect(r.map((x) => x.cafe.id)).toEqual(['c', 'b']);
    expect(r[0].envies.map((e) => e.slug)).toEqual(['specialite', 'brunch']);
  });

  it('« dans le même esprit » n’envoie pas vers un café déjà proposé « autour »', () => {
    const me = row('a', 50.6, ['brunch']);
    const all = [me, row('b', 50.601, ['brunch']), row('c', 50.602), row('d', 50.603), row('e', 50.7, ['brunch'])];
    const { nearby, spirit } = cafeLinks(me, all);
    expect(nearby.map((x) => x.cafe.id)).toEqual(['b', 'c', 'd']);
    expect(spirit.map((x) => x.cafe.id)).toEqual(['e']);
  });
});

describe('graphe', () => {
  const rows = [
    row('a', 50.600, ['brunch'], { quartier: 'Outremeuse' }), row('b', 50.601, ['brunch']), row('c', 50.602, ['brunch']),
    row('draft', 50.6005, ['brunch'], { status: 'draft' }), row('verif', 50.6006, ['brunch'], { status: 'to_verify' }),
    row('ferme', 50.6007, ['brunch'], { status: 'closed' }), row('pause', 50.603, ['terrasse'], { status: 'temp_closed' }),
  ];
  const g = buildGraph(rows);
  const ids = JSON.stringify(graphJson(g, 'https://wheres.coffee'));

  it('n’expose aucun café non publié (ni brouillon, ni à vérifier, ni fermé)', () => {
    expect(g.cafes.map((c) => c.id).sort()).toEqual(['a', 'b', 'c', 'pause']);
    for (const bad of ['cafe-draft', 'cafe-verif', 'cafe-ferme']) expect(ids).not.toContain(bad);
  });

  it('relie pays → ville → envies et quartiers → cafés, avec les chemins publics', () => {
    expect(g.countries[0].cities[0].path).toBe('/fr/belgique/liege/');
    const city = g.cities[0];
    expect(city.cafes).toHaveLength(4);
    expect(city.envies.map((e) => [e.slug, e.path, e.cafes.length])).toEqual([['brunch', '/fr/belgique/liege/cafes/brunch/', 3]]);
    expect(city.quartiers.map((q) => [q.name, q.path, q.cafes.length])).toEqual([['Centre', '/fr/belgique/liege/quartier/centre/', 3], ['Outremeuse', undefined, 1]]);
    // Pages thématiques et quartier : seulement celles qui atteignent 3 cafés (la gare liste les plus proches).
    expect(city.pages.map((p) => [p.path, p.cafes.length])).toEqual([
      ['/fr/belgique/liege/cafes/brunch/', 3], ['/fr/belgique/liege/cafes/gare-guillemins/', 4], ['/fr/belgique/liege/quartier/centre/', 3],
    ]);
    expect(ids).toContain('"url":"https://wheres.coffee/fr/belgique/liege/quartier/centre/"');
    expect(g.cafes.find((c) => c.id === 'a')!.path).toBe('/fr/belgique/liege/cafe-a/');
  });

  it('date la ville par sa dernière mise à jour, café compris', () => {
    const later = new Date('2026-12-15T00:00:00Z');
    const g2 = buildGraph([row('a', 50.6), row('b', 50.61, [], { updatedAt: later })]);
    expect(g2.cities[0].lastmod).toEqual(later);
  });

  it('ne garde que les villes publiées qui ont au moins un café listé', () => {
    expect(buildGraph([row('x', 50.6, [], { status: 'draft' })]).cities).toEqual([]);
  });
});
