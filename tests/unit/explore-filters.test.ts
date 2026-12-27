import { describe, expect, it } from 'vitest';
import { attrLabel, envieOf, envieUrl, readFilters, sortOf, suggestEnvies, toggledUrl } from '../../src/lib/explore-filters';

const u = (s: string) => new URL(s, 'https://wheres.coffee');

describe('filtres Explorer', () => {
  it('lit l’état de l’URL', () => {
    expect(readFilters(u('/fr/explore/?q=bali&tag=matcha&tag=matcha&nonvisites=1').searchParams)).toEqual({ q: 'bali', tags: ['matcha'], unvisited: true });
  });

  it('bascule un filtre sans JS, en gardant le reste', () => {
    expect(toggledUrl(u('/fr/explore/?q=rue&tag=brunch&toggle=tag:matcha'))).toBe('/fr/explore/?q=rue&tag=brunch&tag=matcha');
    expect(toggledUrl(u('/fr/explore/?tag=brunch&tag=matcha&toggle=tag:brunch'))).toBe('/fr/explore/?tag=matcha');
    expect(toggledUrl(u('/fr/explore/?toggle=nonvisites'))).toBe('/fr/explore/?nonvisites=1');
    expect(toggledUrl(u('/fr/explore/?nonvisites=1&toggle=nonvisites'))).toBe('/fr/explore/');
    expect(toggledUrl(u('/fr/explore/?q=x&tag=a&toggle=tout'))).toBe('/fr/explore/');
    expect(toggledUrl(u('/fr/explore/?q=&tag=a&toggle=tag:b'))).toBe('/fr/explore/?tag=a&tag=b');
    expect(toggledUrl(u('/fr/explore/?tag=a'))).toBeNull();
  });

  it('libellé court, même donnée', () => {
    expect(attrLabel('chiens')).toBe('Chiens admis');
    expect(attrLabel('matcha')).toBe('Matcha');
  });

  const dispo = new Set(['matcha', 'brunch', 'filtre', 'chiens', 'maintenant']);
  it('un mot qui nomme un filtre est ce filtre : accents, casse, espaces, libellés long et court', () => {
    expect(envieOf('matcha', dispo)).toBe('matcha');
    expect(envieOf('  BRUNCH ', dispo)).toBe('brunch');
    expect(envieOf('Café   filtre', dispo)).toBe('filtre');
    expect(envieOf('cafe filtre', dispo)).toBe('filtre');
    expect(envieOf('chiens admis', dispo)).toBe('chiens');
    expect(envieOf('Chiens bienvenus', dispo)).toBe('chiens');
  });
  it('un nom proche d’un filtre, un filtre sans café ou un mot vide restent une recherche de texte', () => {
    expect(envieOf('matcha bar', dispo)).toBeNull();
    expect(envieOf('brunchs', dispo)).toBeNull();
    expect(envieOf('terrasse', dispo)).toBeNull(); // aucun café avec terrasse ici
    expect(envieOf('maintenant', dispo)).toBeNull(); // pas une envie
    expect(envieOf('', dispo)).toBeNull();
  });
  it('lien direct : le mot devient le filtre, sans mot résiduel, le reste est gardé', () => {
    expect(envieUrl(u('/fr/explore/?q=Matcha'), dispo)).toBe('/fr/explore/?tag=matcha');
    expect(envieUrl(u('/fr/carte/?q=brunch&tag=maintenant&nonvisites=1&tri=likes'), dispo)).toBe('/fr/carte/?tag=maintenant&nonvisites=1&tri=likes&tag=brunch');
    expect(envieUrl(u('/fr/explore/?q=matcha&tag=matcha'), dispo)).toBe('/fr/explore/?tag=matcha');
    expect(envieUrl(u('/fr/explore/?q=rue+matcha'), dispo)).toBeNull();
    expect(envieUrl(u('/fr/explore/?tag=matcha'), dispo)).toBeNull();
  });
  it('suggestions : seuls les filtres qui ont des cafés, avec leur nombre', () => {
    expect(suggestEnvies([{ tags: ['matcha', 'chiens'] }, { tags: ['matcha'] }, { tags: [] }])).toEqual([
      { n: 'Matcha', k: ['matcha'], c: 2 }, { n: 'Chiens admis', k: ['chiens', 'chiens bienvenus', 'chiens admis'], c: 1 },
    ]);
  });
});

// Issue 145 : le Wi-Fi annoncé n'est pas une autorisation de s'installer avec un ordinateur.
describe('travailler : Wi-Fi annoncé et lieu où travailler restent deux choses', async () => {
  const { enviesFor, matchesFilters, tagLabel, WORK_PLACE } = await import('../../src/domain/cafes');
  const { ATTRIBUTES, QUESTIONS } = await import('../../src/domain/contributions');
  const { cityPages } = await import('../../src/lib/themes');
  const base = { slug: 'x', name: 'X', address: 'rue', quartier: null, lat: 50.64, lon: 5.57 };
  const cafes = [
    { ...base, id: 'wifi', tags: ['teletravail'], specialties: [] },
    { ...base, id: 'travail', tags: [], specialties: [WORK_PLACE] },
    { ...base, id: 'les-deux', tags: ['teletravail'], specialties: [WORK_PLACE] },
    { ...base, id: 'rien', tags: [], specialties: [] },
    { ...base, id: 'wifi-2', tags: ['teletravail'], specialties: [] },
  ];
  const ids = (list: { id: string }[]) => list.map((c) => c.id);

  it('le filtre porte le nom de ce qu’il sait : le Wi-Fi annoncé, pas le télétravail ni les prises', () => {
    expect([tagLabel('teletravail'), attrLabel('teletravail')]).toEqual(['Wi-Fi annoncé', 'Wi-Fi annoncé']);
    expect(ids(cafes.filter((c) => matchesFilters(c, ['teletravail'], '')))).toEqual(['wifi', 'les-deux', 'wifi-2']);
  });

  it('« wifi », « Wi-Fi annoncé » et l’ancien mot « télétravail » mènent au même filtre', () => {
    const available = new Set(['teletravail']);
    expect(['wifi', 'Wi-Fi', 'wi-fi annoncé', 'télétravail', 'teletravail'].map((q) => envieOf(q, available))).toEqual(Array(5).fill('teletravail'));
    expect(envieOf('ordinateur', available)).toBeNull();
  });

  it('« Pour travailler » : même ensemble sur l’accueil, la page ville et la page thématique, sans doublon, chaque café avec son motif', () => {
    const envie = enviesFor(cafes).find((e) => e.slug === 'travailler')!;
    const page = cityPages({ slug: 'liege', name: 'Liège', verified: [] }, cafes as never).find((p) => p.slug === 'travailler')!;
    expect(ids(envie.cafes)).toEqual(['wifi', 'travail', 'les-deux', 'wifi-2']);
    expect(ids(page.cafes.map((x) => x.cafe))).toEqual(ids(envie.cafes));
    expect(page.cafes.map((x) => x.note)).toEqual(['Annonce le Wi-Fi', 'Se présente comme un lieu où travailler', 'Se présente comme un lieu où travailler et annonce le Wi-Fi', 'Annonce le Wi-Fi']);
    expect(`${envie.blurb} ${JSON.stringify(page)}`).not.toMatch(/prises/i);
  });

  it('un membre qui confirme qu’on peut y travailler ne fait pas annoncer le Wi-Fi', () => {
    expect(ATTRIBUTES[QUESTIONS.laptop]).toEqual({ column: 'specialties', value: WORK_PLACE });
    expect(ATTRIBUTES.teletravail).toEqual({ column: 'tags', value: 'teletravail' }); // les contributions et annulations d'avant restent lisibles
  });
});

describe('tri d’Explorer', () => {
  it('invité ou membre sans visite : ordre alphabétique, rien dans l’URL', () => {
    expect(sortOf(null, false)).toEqual({ tri: '', url: '' });
    expect(sortOf('nom', false)).toEqual({ tri: '', url: '' });
    expect(sortOf('moi', false)).toEqual({ tri: '', url: '' });
  });
  it('membre avec des visites : ses cafés les plus fréquentés par défaut, « nom » pour l’alphabet', () => {
    expect(sortOf(null, true)).toEqual({ tri: 'moi', url: '' });
    expect(sortOf('n’importe quoi', true)).toEqual({ tri: 'moi', url: '' });
    expect(sortOf('nom', true)).toEqual({ tri: '', url: 'nom' });
  });
  it('les tris demandés passent tels quels', () => {
    for (const has of [true, false]) for (const t of ['likes', 'visites'] as const) expect(sortOf(t, has)).toEqual({ tri: t, url: t });
  });
});
