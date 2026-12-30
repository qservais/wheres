import { describe, expect, it } from 'vitest';
import { streetOf, suggest, type SuggestData } from '../../src/lib/search-suggest';

const data: SuggestData = {
  cafes: [
    { n: 'Baliô Café', a: 'Rue de la Cathédrale 56', d: 'Saint-Paul / Cathédrale', h: '/fr/belgique/liege/balio-cafe/' },
    { n: 'Constantin Café', a: 'Rue de la Cathédrale 32', d: 'Saint-Paul / Cathédrale', h: '/fr/belgique/liege/constantin-cathedrale/' },
    { n: 'Constantin Café', a: 'Rue des Mineurs 21', d: 'Hors-Château', h: '/fr/belgique/liege/constantin-mineurs/' },
    { n: 'Pas de quartier', a: 'Quai 3', d: null, h: '/fr/belgique/liege/pdq/' },
  ],
  cities: [{ n: 'Liège', h: '/fr/belgique/liege/' }],
};

describe('suggest', () => {
  it('champ vide : villes puis quartiers (avec le vrai nombre de cafés)', () => {
    expect(suggest(data, '').map((s) => `${s.kind}:${s.label}:${s.sub}`)).toEqual([
      'ville:Liège:Ville', 'quartier:Hors-Château:Quartier · 1 café', 'quartier:Saint-Paul / Cathédrale:Quartier · 2 cafés',
    ]);
  });
  it('sans accents ni casse', () => {
    expect(suggest(data, 'BALIO').map((s) => s.label)).toEqual(['Baliô Café']);
    expect(suggest(data, 'liege')[0]).toMatchObject({ kind: 'ville', href: '/fr/belgique/liege/' });
  });
  it('une adresse = une suggestion : les deux adresses d’une enseigne restent distinctes', () => {
    const c = suggest(data, 'constantin').filter((s) => s.kind === 'cafe');
    expect(c.map((s) => s.href)).toEqual(['/fr/belgique/liege/constantin-cathedrale/', '/fr/belgique/liege/constantin-mineurs/']);
  });
  it('plusieurs villes : le café d’ailleurs mène à sa fiche, sa rue et son quartier ne vident pas la liste', () => {
    const ailleurs: SuggestData = { ...data, cafes: [...data.cafes, { n: 'Café Jambois', a: 'Rue de Dave 4', d: 'Jambes', h: '/fr/belgique/namur/jambois/', v: 'Namur' }] };
    expect(suggest(ailleurs, 'jamb')).toEqual([{ kind: 'cafe', label: 'Café Jambois', sub: 'Rue de Dave 4 · Namur', href: '/fr/belgique/namur/jambois/' }]);
    expect(suggest(ailleurs, 'dave').map((s) => s.kind)).toEqual(['cafe']);
    expect(suggest(ailleurs, '').map((s) => s.label)).not.toContain('Jambes');
  });
  it('rue et quartier remplissent la recherche', () => {
    const r = suggest(data, 'cathedrale');
    expect(r.find((s) => s.kind === 'rue')).toMatchObject({ label: 'Rue de la Cathédrale', q: 'Rue de la Cathédrale', sub: 'Rue · 2 cafés' });
    expect(r.find((s) => s.kind === 'quartier')).toMatchObject({ q: 'Saint-Paul / Cathédrale' });
  });
  it('un filtre se propose par son nom, avant le reste, sans cacher les cafés au nom proche', () => {
    const d: SuggestData = { ...data, cafes: [...data.cafes, { n: 'Matcha Bar', a: 'Rue Neuve 1', d: null, h: '/fr/belgique/liege/matcha-bar/' }], envies: [{ n: 'Matcha', k: ['matcha'], c: 7 }, { n: 'Chiens admis', k: ['chiens', 'chiens bienvenus', 'chiens admis'], c: 1 }] };
    const r = suggest(d, 'MATC');
    expect(r[0]).toEqual({ kind: 'filtre', label: 'Matcha', sub: 'Filtre · 7 cafés', q: 'Matcha' });
    expect(r.map((s) => s.label)).toContain('Matcha Bar');
    expect(suggest(d, 'bienvenus')[0]).toMatchObject({ kind: 'filtre', label: 'Chiens admis', sub: 'Filtre · 1 café' });
    expect(suggest(d, '').some((s) => s.kind === 'filtre')).toBe(false); // champ vide : inchangé
    expect(suggest(d, 'at').some((s) => s.kind === 'filtre')).toBe(false); // milieu d'un mot : pas un filtre
    expect(suggest(data, 'matcha')).toEqual([]); // page sans filtres
  });
  it('aucun résultat inventé', () => expect(suggest(data, 'zzz')).toEqual([]));
  it('streetOf retire le numéro', () => {
    expect(streetOf('Rue Charles Magnette 2/A')).toBe('Rue Charles Magnette');
    expect(streetOf('Quai 3, 4000 Liège')).toBe('Quai');
    expect(streetOf('Boulevard Raymond Poincaré 7 (Médiacité, rez), 4020 Liège')).toBe('Boulevard Raymond Poincaré');
  });
});
