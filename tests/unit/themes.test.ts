import { describe, expect, it } from 'vitest';
import type { CafeMenu } from '../../src/db/schema';
import { quartierSlug } from '../../src/domain/cafes';
import { cityFaq, cityPages, hoursCoverage, jsonLdFaq, menuPrices, verifiedLabel, type HourRow, type ThemeCafe } from '../../src/lib/themes';

const DEC = new Date('2026-12-20T12:00:00Z');
const city = { slug: 'liege', name: 'Liège', verified: [DEC] };
const cafe = (id: string, tags: string[] = [], extra: Partial<ThemeCafe> = {}): ThemeCafe => ({
  id, slug: `cafe-${id}`, name: `Café ${id}`, quartier: 'Centre / Carré', lat: 50.64, lon: 5.57, tags, status: 'published', ...extra,
});
const hour = (cafeId: string, weekday: number, opens: string, closes = '17:00'): HourRow => ({ cafeId, weekday, opens, closes, verifiedAt: DEC });
const plain = (s?: string) => s?.replace(/\u00A0/g, ' '); // les heures portent des espaces insécables
const find = (pages: ReturnType<typeof cityPages>, path: string) => pages.find((p) => p.path === path);

describe('seuil de 3 cafés', () => {
  it('une page thématique existe à 3 cafés, pas à 2 (donc 404, hors sitemap, sans lien)', () => {
    const cafes = [cafe('a', ['brunch', 'teletravail']), cafe('b', ['brunch', 'teletravail']), cafe('c', ['brunch'])];
    const pages = cityPages(city, cafes);
    expect(find(pages, 'cafes/brunch/')?.cafes).toHaveLength(3);
    expect(find(pages, 'cafes/travailler/')).toBeUndefined();
    expect(find(cityPages(city, cafes.slice(0, 2)), 'cafes/brunch/')).toBeUndefined();
  });

  it('même seuil pour un quartier, avec un slug sans accent ni barre', () => {
    const cafes = [cafe('a'), cafe('b'), cafe('c'), cafe('d', [], { quartier: 'Outremeuse' }), cafe('e', [], { quartier: 'Outremeuse' }), cafe('f', [], { quartier: null })];
    const quartiers = cityPages(city, cafes).filter((p) => p.kind === 'quartier');
    expect(quartiers.map((p) => [p.path, p.cafes.length])).toEqual([['quartier/centre-carre/', 3]]);
    expect(quartiers[0].h1).toBe('Les cafés du Carré');
    expect(['Hors-Château / Marché', 'Centre', 'Le Carré', 'Centre / Carré'].map(quartierSlug)).toEqual(['hors-chateau-marche', 'centre', 'centre-carre', 'centre-carre']); // Le Carré garde l'adresse et le sticker d'avant
  });

  it('un quartier sans titre soigné prend le gabarit générique dès 3 cafés', () => {
    const page = find(cityPages(city, ['a', 'b', 'c'].map((id) => cafe(id, [], { quartier: 'Outremeuse' }))), 'quartier/outremeuse/')!;
    expect(page.title).toBe('Cafés du quartier Outremeuse à Liège : 3 adresses');
    expect(page.h1).toBe('Les cafés du quartier Outremeuse');
  });

  it('le repère « gare » ne vaut que pour sa ville et suit le même seuil', () => {
    const cafes = ['a', 'b', 'c'].map((id) => cafe(id));
    expect(find(cityPages(city, cafes), 'cafes/gare-guillemins/')).toBeDefined();
    expect(find(cityPages(city, cafes.slice(0, 2)), 'cafes/gare-guillemins/')).toBeUndefined();
    expect(find(cityPages({ ...city, slug: 'namur', name: 'Namur' }, cafes), 'cafes/gare-guillemins/')).toBeUndefined();
  });
});

describe('travailler : la page ne prête à un lieu que ce qu’il annonce', () => {
  const work = { specialties: ['espresso bar', 'télétravail'] };
  const cafes = [cafe('a', ['teletravail'], work), cafe('b', ['teletravail']), cafe('c', ['terrasse'], work), cafe('d', ['terrasse'])];

  it('un lieu qui se présente comme un endroit où travailler compte pour le seuil, sans le tag', () => {
    const page = find(cityPages(city, cafes), 'cafes/travailler/')!;
    expect(page.cafes.map((x) => x.cafe.id)).toEqual(['a', 'b', 'c']);
    expect(find(cityPages(city, cafes.slice(0, 2)), 'cafes/travailler/')).toBeUndefined();
  });

  it('note par café : le Wi-Fi seulement s’il est annoncé, jamais les prises', () => {
    const page = find(cityPages(city, cafes), 'cafes/travailler/')!;
    expect(page.cafes.map((x) => x.note)).toEqual([
      'Se présente comme un lieu où travailler et annonce le Wi-Fi',
      'Annonce le Wi-Fi',
      'Se présente comme un lieu où travailler',
    ]);
  });

  it('titre et accroche sans « Wi-Fi et prises »', () => {
    const page = find(cityPages(city, cafes), 'cafes/travailler/')!;
    expect(page.title).toBe('Cafés où travailler ou étudier à Liège : 3 adresses');
    expect(page.h1).toBe('Où travailler dans un café à Liège');
    expect(page.lead).toBe('3 cafés du guide annoncent le Wi-Fi ou se présentent comme un lieu où travailler à Liège.');
    expect(page.intro).toBe('3 cafés du guide annoncent le Wi-Fi ou se présentent comme un lieu où travailler à Liège. Sous chaque café, ce que le lieu annonce lui-même, rien de plus. Fiches vérifiées en décembre 2026.');
    expect(JSON.stringify(page)).not.toMatch(/prises/i);
    expect(page.tag).toBe('teletravail'); // l'envie « Pour travailler » retrouve sa page par ce tag
    expect(page.label).toBe('Où travailler'); // la page est plus large que le filtre : elle ne porte pas son libellé
  });
});

describe('tri', () => {
  it('thème à tag : ordre reçu (alphabétique en base), titre et libellé du thème', () => {
    const page = find(cityPages(city, [cafe('a', ['torrefaction']), cafe('b'), cafe('c', ['torrefaction']), cafe('d', ['torrefaction'])]), 'cafes/torrefacteurs/')!;
    expect(page.cafes.map((x) => x.cafe.id)).toEqual(['a', 'c', 'd']);
    expect(page.title).toBe('Torréfacteurs à Liège : 3 cafés qui torréfient sur place');
    expect(page.tag).toBe('torrefaction');
    expect(page.intro).toContain('Fiches vérifiées en décembre 2026.');
  });

  it('ouvert le dimanche : par heure d’ouverture, avec les horaires du jour', () => {
    const cafes = ['a', 'b', 'c', 'd'].map((id) => cafe(id));
    const hours = [hour('a', 6, '10:00'), hour('b', 6, '08:30', '12:00'), hour('b', 6, '14:00', '18:00'), hour('c', 6, '09:00'), hour('d', 0, '07:00')];
    const page = find(cityPages(city, cafes, hours), 'cafes/ouvert-dimanche/')!;
    expect(page.cafes.map((x) => x.cafe.id)).toEqual(['b', 'c', 'a']);
    expect(page.cafes[0].hours).toEqual([{ day: 'Dimanche', slots: ['08\u202Fh\u202F30–12\u202Fh\u202F00', '14\u202Fh\u202F00–18\u202Fh\u202F00'] }]);
  });

  it('gare : les 5 plus proches, du plus près au plus loin, distance à vol d’oiseau', () => {
    const cafes = [0.03, 0.001, 0.02, 0.005, 0.04, 0.01].map((d, i) => cafe(String(i), [], { lat: 50.624728 + d, lon: 5.567065 }));
    const page = find(cityPages(city, cafes), 'cafes/gare-guillemins/')!;
    expect(page.cafes.map((x) => x.cafe.id)).toEqual(['1', '3', '5', '2', '0']);
    expect(page.cafes[0].note).toBe('110\u00A0m de la gare des Guillemins, à vol d’oiseau');
    expect(page.faq.map((f) => f.q)).toEqual(['Dans quels quartiers de Liège sont ces cafés ?']);
  });
});

describe('couverture des horaires', () => {
  const cafes = [cafe('a', ['brunch']), cafe('b', ['brunch']), cafe('c', ['brunch']), cafe('d'), cafe('pause', [], { status: 'temp_closed' })];
  const hours = [hour('a', 5, '09:00'), hour('a', 6, '10:00'), hour('b', 5, '09:00'), hour('d', 6, '10:00'), hour('pause', 6, '10:00')];

  it('dit combien de cafés ont des horaires, et quand ils ont été vérifiés', () => {
    expect(hoursCoverage(cafes, hours).label).toBe('Horaires vérifiés pour 3 des 5 cafés du guide, en décembre 2026.');
    expect(hoursCoverage(cafes, []).label).toBe('');
  });

  it('pas de page « dimanche » sous 3 cafés ouverts ; une fiche en pause ne compte pas', () => {
    expect(find(cityPages(city, cafes, hours), 'cafes/ouvert-dimanche/')).toBeUndefined();
    const page = find(cityPages(city, cafes, [...hours, hour('b', 6, '11:00')]), 'cafes/ouvert-dimanche/')!;
    expect(page.cafes.map((x) => x.cafe.id)).toEqual(['a', 'd', 'b']);
    expect(page.lead).toBe('3 cafés du guide ouvrent le dimanche à Liège. Horaires vérifiés pour 3 des 5 cafés du guide, en décembre 2026.');
    expect(page.intro).toBe(`${page.lead} Un café absent de cette liste n’est pas forcément fermé le dimanche. Fiches vérifiées en décembre 2026.`);
  });

  it('brunch : horaires du week-end seulement quand ils sont en base, « fermé » si le jour manque', () => {
    const brunch = find(cityPages(city, cafes, hours), 'cafes/brunch/')!;
    const sat = { day: 'Samedi', slots: ['09\u202Fh\u202F00–17\u202Fh\u202F00'] };
    expect(brunch.cafes.map((x) => x.hours)).toEqual([[sat, { day: 'Dimanche', slots: ['10\u202Fh\u202F00–17\u202Fh\u202F00'] }], [sat, { day: 'Dimanche', slots: [] }], undefined]);
    const q = brunch.faq.find((f) => f.q === 'Lesquels sont ouverts le dimanche ?')!;
    expect(q.a).toBe('Horaires connus pour 2 des 3 cafés de cette page. Ouvert le dimanche :');
    expect(q.links).toEqual([{ name: 'Café a', path: 'cafe-a/' }]);
    expect(brunch.faq.map((f) => f.q)).toEqual(['Dans quels quartiers de Liège sont ces cafés ?', 'Lesquels sont ouverts le dimanche ?', 'Lequel est le plus proche de la gare des Guillemins ?']);
    expect(brunch.faq[2]).toEqual({ q: 'Lequel est le plus proche de la gare des Guillemins ?', a: 'À 1,7\u00A0km de la gare des Guillemins, à vol d’oiseau :', links: [{ name: 'Café a', path: 'cafe-a/' }] });
  });
});

describe('dates et prix', () => {
  it('le mois vient des dates, et une période s’étale si les vérifications s’étalent', () => {
    expect(verifiedLabel([DEC, new Date('2026-12-21T12:00:00Z')])).toBe('en décembre 2026');
    expect(verifiedLabel([new Date('2027-02-03T12:00:00Z'), DEC])).toBe('entre décembre 2026 et février 2027');
  });

  const menu = (items: [string, number | null][]): CafeMenu => ({ source_url: 'https://exemple.be/carte', source_type: 'site', retrieved_at: '2026-12-20', sections: [{ name: 'Cafés', items: items.map(([name, price]) => ({ name, price, note: null })) }] });
  const menus = new Map([
    ['a', menu([['Espresso Double', 3.5], ['Espresso · Blend', 3.3], ['Espresso — Single Origin', 3.7], ['Salty cappuccino', 4.6], ['Flat White', 4.7], ['Matcha Latte', 5.5]])],
    ['b', menu([['Expresso', 2.5], ['Cappuccino', 4], ['MOG Matcha', null], ['Matcha latte vanille', 6.5]])],
  ]);

  it('prix relevés : seulement l’article qui porte exactement le nom de la boisson', () => {
    expect(menuPrices(menus.get('a')!)).toEqual([3.3, null, 4.7, 5.5]);
    expect(menuPrices(menus.get('b')!)).toEqual([2.5, 4, null, null]);
  });

  it('matcha : le prix relevé accompagne le café, avec la date de la carte', () => {
    const page = find(cityPages(city, ['a', 'b', 'c'].map((id) => cafe(id, ['matcha'])), [], menus), 'cafes/matcha/')!;
    expect(page.cafes.map((x) => x.note)).toEqual(['Matcha latte : 5,50\u00A0€ (prix relevé le 20/12/2026)', undefined, undefined]);
  });

  it('FAQ de la ville : compte, pages existantes seulement, quartiers, fourchette de l’espresso', () => {
    const cafes = [cafe('a', ['brunch']), cafe('b', ['brunch']), cafe('c', ['brunch']), cafe('d', [], { quartier: 'Outremeuse' })];
    const faq = cityFaq(city, cafes, cityPages(city, cafes), menus);
    expect(faq.map((f) => f.q)).toEqual([
      'Combien de coffee shops compte le guide à Liège ?', 'Où bruncher à Liège ?', 'Dans quels quartiers de Liège sont les cafés ?', 'Combien coûte un espresso à Liège ?',
    ]);
    expect(faq[0].a).toBe('4 adresses, vérifiées en décembre 2026.');
    expect(faq[1].links![0]).toEqual({ name: 'Où bruncher à Liège', path: 'cafes/brunch/' });
    expect(faq[2].a).toBe('Centre / Carré (3), Outremeuse (1).');
    expect(faq[3].a).toBe('De 2,50\u00A0€ à 3,30\u00A0€, sur 2 cartes relevées en décembre 2026.');
    expect(cityFaq(city, cafes, [], new Map()).map((f) => f.q)).toHaveLength(2);
    expect(jsonLdFaq(faq).mainEntity[1].acceptedAnswer.text).toBe('3 cafés du guide proposent un brunch à Liège. Où bruncher à Liège, Café a, Café b, Café c');
  });

  it('aucun tiret cadratin dans les textes générés', () => {
    const cafes = ['a', 'b', 'c'].map((id) => cafe(id, ['specialty', 'brunch', 'terrasse', 'matcha', 'torrefaction', 'chiens', 'teletravail']));
    const pages = cityPages(city, cafes, cafes.map((c) => hour(c.id, 6, '10:00')), menus);
    expect(pages.map((p) => p.slug)).toEqual(['specialite', 'brunch', 'terrasse', 'matcha', 'torrefacteurs', 'chiens-admis', 'travailler', 'ouvert-dimanche', 'gare-guillemins', 'centre-carre']);
    expect(JSON.stringify([pages, cityFaq(city, cafes, pages, menus)])).not.toContain('—');
  });
});
