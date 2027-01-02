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
const le = (i: number) => new Date(Date.UTC(2027, 0, 2 + i)).toISOString().slice(0, 10), ferme = (...jours: number[]) => ({ h: toujours.h.filter(([d]) => !jours.includes(d)), x: [] });
it('magazine : les photos de Quentin d’abord, à tour de rôle ; les autres à défaut', () => {
  const maison = { maison: true }, list = [...['a', 'b', 'c', 'd', 'e', 'f'].map((id) => cafe(id)), ...['q1', 'q2', 'q3'].map((id) => cafe(id, { photo: maison, times: ferme(6) }))];
  const jours = Array.from({ length: 60 }, (_, i) => magazine(list, le(i)));
  for (const [i, l] of jours.entries()) expect(l[0].id.startsWith('q')).toBe(new Date(le(i)).getUTCDay() !== 0); // le dimanche, les trois sont fermés
  expect(new Set(jours.slice(0, 7).map((l) => l[0].id).filter((id) => id.startsWith('q'))).size).toBe(3);
  expect(jours[0].slice(0, 3).every((c) => c.id.startsWith('q'))).toBe(true);
  expect(jours.every((l) => new Set(l).size === list.length)).toBe(true); // chaque adresse une fois
});
it('magazine : jamais deux jours de suite, même avec une ou deux photos de Quentin et des fermetures', () => {
  for (const n of [1, 2, 3, 5]) for (let f = 0; f < 7; f++) {
    const list = [...['a', 'b', 'c'].map((id) => cafe(id)), ...Array.from({ length: n }, (_, i) => cafe(`q${i}`, { photo: { maison: true }, times: ferme((f + i) % 7, 6) }))];
    const jours = Array.from({ length: 90 }, (_, i) => magazine(list, le(i))[0].id);
    expect(jours.filter((id, i) => id === jours[i - 1])).toEqual([]);
  }
  // Sur un an. Avec une fermeture exceptionnelle, à partir de trois : à une ou deux, une seule redite reste possible au changement de bloc.
  for (const n of [1, 2, 3, 5]) {
    const list = [cafe('a'), cafe('b'), ...Array.from({ length: n }, (_, i) => cafe(`q${i}`, { photo: { maison: true }, times: { h: toujours.h, x: i || n < 3 ? [] : [['2027-03-13', '', '']] } }))];
    const jours = Array.from({ length: 365 }, (_, i) => magazine(list, le(i))[0].id);
    expect(jours.filter((id, i) => id === jours[i - 1])).toEqual([]);
  }
  const seul = [cafe('a', { times: ferme(0, 1, 2, 3, 4, 5) }), cafe('b')]; // un seul ouvert : il reste, plutôt qu'un café fermé
  expect(magazine(seul, '2027-01-05')[0].id).toBe('b');
  expect(magazine(seul, '2027-01-06')[0].id).toBe('b');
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
