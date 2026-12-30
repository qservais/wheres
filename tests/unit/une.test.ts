import { expect, it } from 'vitest';
import { angle, choisirUne, magazine, numero, semaine, type UneCafe } from '../../src/lib/une';
import { avecVille, villeConsultee } from '../../src/lib/ville';

const now = new Date('2026-12-30T09:00:00Z'), avant = (min: number) => new Date(+now - min * 60_000);
it('une : escale, puis tampon frais, puis habitude, puis magazine', () => {
  expect(choisirUne({ escale: true, tampon: avant(5), dhab: true, now })).toBe('escale');
  expect(choisirUne({ escale: false, tampon: avant(5), dhab: true, now })).toBe('carnet');
  expect(choisirUne({ escale: false, tampon: avant(119), dhab: false, now })).toBe('carnet');
  expect(choisirUne({ escale: false, tampon: avant(120), dhab: true, now })).toBe('dhab');
  expect(choisirUne({ escale: false, tampon: avant(-5), dhab: false, now })).toBe('magazine'); // horloge en avance : pas de visite future
  expect(choisirUne({ escale: false, tampon: null, dhab: false, now })).toBe('magazine');
});

const toujours = { h: [0, 1, 2, 3, 4, 5, 6].map((d): [number, string, string] => [d, '08:00', '18:00']), x: [] };
const cafe = (id: string, o: Partial<UneCafe> = {}): UneCafe => ({ id, name: id, quartier: 'Centre', status: 'published', tags: [], photo: {}, times: toujours, ...o });
it('magazine : stable dans la journée, une autre adresse le lendemain, toute la ville avant une redite', () => {
  const list = ['a', 'b', 'c', 'd', 'e'].map((id) => cafe(id)), first = (day: string) => magazine(list, day)[0].id;
  expect(first('2026-12-28')).toBe(first('2026-12-28'));
  expect(magazine([...list].reverse(), '2026-12-28')[0].id).toBe(first('2026-12-28'));
  const jours = Array.from({ length: 12 }, (_, i) => first(new Date(Date.UTC(2026, 11, 28 + i)).toISOString().slice(0, 10)));
  expect(new Set(jours).size).toBe(5);
});
it('magazine : jamais la même adresse deux jours de suite, même avec un jour de fermeture', () => {
  for (let ferme = 0; ferme < 7; ferme++) {
    const list = ['a', 'b', 'c', 'd', 'e'].map((id, i) => cafe(id, { times: i < 2 ? { h: toujours.h.filter(([d]) => d !== ferme), x: [] } : toujours }));
    const jours = Array.from({ length: 40 }, (_, i) => magazine(list, new Date(Date.UTC(2026, 11, 28 + i)).toISOString().slice(0, 10))[0].id);
    expect(jours.filter((id, i) => id === jours[i - 1])).toEqual([]);
  }
});
it('magazine : ni sans photo, ni fermé pour un temps ; ce qui n’ouvre pas ce jour-là passe derrière', () => {
  const list = [cafe('a', { photo: null }), cafe('b', { status: 'temp_closed' }), cafe('c', { times: { h: [[0, '08:00', '18:00']], x: [] } }), cafe('d')];
  expect(magazine(list, '2026-12-30').map((c) => c.id)).toEqual(['d', 'c']);
  expect(magazine([], '2026-12-30')).toEqual([]);
});
it('angle : un fait de la fiche', () => {
  expect(angle(cafe('a', { badges: ['new', 'popular'], tags: ['matcha'] }))).toBe('Nouveau dans le guide');
  expect(angle(cafe('a', { tags: ['patisserie'] }))).toBe('Café et pâtisseries');
  expect(angle(cafe('a'))).toBe('Quartier Centre');
});
it('numéro et semaine : lundi, et passage d’année', () => {
  expect([numero('2026-12-30'), numero('2027-01-03'), numero('2027-01-04')]).toEqual([53, 53, 1]);
  expect(semaine('2027-01-04') - semaine('2027-01-03')).toBe(1);
  expect(semaine('2027-01-03')).toBe(semaine('2026-12-28'));
});

const V = [{ slug: 'liege', cafes: 38 }, { slug: 'maastricht', cafes: 3 }, { slug: 'namur', cafes: 4 }, { slug: 'mons', cafes: 0 }];
it('ville : le choix explicite gagne ; une ville inconnue ou vide ne bloque rien', () => {
  expect(villeConsultee(V, { asked: 'namur', saved: 'liege' })).toMatchObject({ ville: { slug: 'namur' }, choisie: true, plusieurs: true });
  expect(villeConsultee(V, { saved: 'maastricht', fallback: 'liege' })).toMatchObject({ ville: { slug: 'maastricht' }, choisie: true });
  expect(villeConsultee(V, { asked: 'mons', fallback: 'namur' })).toMatchObject({ ville: { slug: 'namur' }, choisie: false });
  expect(villeConsultee(V)).toMatchObject({ ville: { slug: 'liege' }, choisie: false });
  expect(villeConsultee(V.slice(0, 1))).toMatchObject({ plusieurs: false });
  expect(villeConsultee([])).toBeNull();
  expect([avecVille('/fr/', 'namur', false), avecVille('/fr/explore/?tag=matcha', 'namur', true)]).toEqual(['/fr/', '/fr/explore/?tag=matcha&ville=namur']);
});
