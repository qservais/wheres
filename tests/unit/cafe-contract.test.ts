import { describe, expect, it } from 'vitest';
import { cafeContract } from '../../src/domain/cafe-contract';
import type { CafeDetail } from '../../src/domain/cafes';
import { PARTNER_STICKERS } from '../../src/lib/stickers';

// Mercredi 10 juin 2026, ni férié ni veille de férié. Bruxelles est à UTC+2.
const at = (hhmm: string) => new Date(`2026-06-10T${hhmm}:00+02:00`);
const SITE = 'https://wheres.coffee';
const photo = { key: 'cafes/x/1.webp', alt: 'Le comptoir', author: 'Ada', platform: 'instagram', sourceUrl: 'https://instagram.com/p/secret', retrievedAt: new Date('2026-05-01T00:00:00Z') };
const week = [0, 1, 2, 3, 4].map((weekday) => ({ weekday, opens: '08:30', closes: '18:00' }));

const cafe = (over: Partial<CafeDetail> = {}): CafeDetail => ({
  id: '01TEST', slug: 'balio-hors-chateau', name: 'Baliô Café (rue Hors-Château)', address: 'Rue Hors-Château 5', postalCode: '4000',
  lat: 50.647, lon: 5.578, quartier: 'Hors-Château', tags: ['specialty', 'inconnu'], specialties: ['specialty coffee', 'Wi-Fi', 'cookies'],
  status: 'published', toConfirm: false, citySlug: 'liege', cityName: 'Liège', countrySlug: 'belgique',
  photo, photos: [photo], badges: ['new'] as CafeDetail['badges'],
  website: 'https://balio.example', instagram: 'https://instagram.com/balio', facebook: null, phone: '+3242230232',
  priceNote: 'Espresso à 2,80 €', editorialFr: 'Un comptoir : du bon café !', editorialAuthor: 'La rédaction',
  menu: { source_url: 'https://balio.example/carte', source_type: 'site', retrieved_at: '2026-05-01', sections: [
    { name: 'Le matin (8 h 30 à 11 h 30)', items: [{ name: 'Espresso', price: 2.8, note: 'origine du mois' }, { name: 'Filtre', price: null, note: null }] },
  ] },
  coordsSource: 'https://osm.example/node/1', verifiedAt: new Date('2026-05-02T00:00:00Z'), updatedAt: new Date('2026-05-03T00:00:00Z'),
  hours: week, hoursSource: { url: 'https://balio.example/horaires', verifiedAt: new Date('2026-05-02T00:00:00Z') }, hoursVerifiedAt: new Date('2026-05-02T00:00:00Z'),
  exceptions: [{ date: '2026-06-12', closed: true, opens: null, closes: null, note: 'Congé', source: 'https://instagram.com/p/annonce' }],
  sources: [{ field: 'horaires', url: 'https://balio.example/horaires', type: 'site', verifiedAt: new Date('2026-05-02T00:00:00Z') }],
  placeId: 'ChIJ-google-place-id',
  ...over,
});
const build = (over: Partial<CafeDetail> = {}, now = at('10:00')) => cafeContract(cafe(over), { now, site: SITE });

/** Forme d'une valeur : types des feuilles, clés triées. Un champ retiré, renommé ou d'un autre type change ce texte. */
const shape = (v: unknown): unknown => v === null ? 'null' : Array.isArray(v) ? v.slice(0, 1).map(shape)
  : typeof v === 'object' ? Object.fromEntries(Object.keys(v as object).sort().map((k) => [k, shape((v as Record<string, unknown>)[k])])) : typeof v;

describe('contrat du détail d’un café (v1)', () => {
  it('forme exacte : aucun champ ne disparaît ni ne change de type', () => {
    // Ce test est le contrat des apps iOS et Android. Y ajouter une ligne est permis ; en retirer ou en changer une demande `v: 2` (docs/api-mobile.md).
    expect(shape(build())).toEqual({
      v: 'number', generatedAt: 'string', timezone: 'string',
      cafe: {
        id: 'string', slug: 'string', name: 'string', shortName: 'string', branch: 'string',
        address: 'string', postalCode: 'string', cityName: 'string', citySlug: 'string', countrySlug: 'string', quartier: 'string', lat: 'number', lon: 'number',
        status: 'string', toConfirm: 'boolean',
        tags: [{ tag: 'string', label: 'string' }], specialties: ['string'],
        description: 'string', priceNote: 'string',
        photos: [{ url: 'string', thumb: 'string', large: 'string', author: 'string', platform: 'string' }],
        sticker: 'null',
        hours: [{ weekday: 'number', opens: 'string', closes: 'string' }], hoursVerifiedAt: 'string',
        exceptions: [{ date: 'string', closed: 'boolean', opens: 'null', closes: 'null', note: 'string' }],
        open: { state: 'string', lead: 'string', rest: 'string' },
        menu: { priced: 'boolean', delivery: 'boolean', sections: [{ name: 'string', detail: 'string', items: [{ name: 'string', price: 'number', note: 'string' }] }] },
        links: { website: 'string', instagram: 'string', facebook: 'null', phone: 'string' },
        url: 'string',
      },
    });
  });

  it('valeurs : version, fuseau, URL canonique, médias relatifs, libellés', () => {
    const r = build(), c = r.cafe;
    expect(r).toMatchObject({ v: 1, generatedAt: '2026-06-10T08:00:00.000Z', timezone: 'Europe/Brussels' });
    expect(c.url).toBe('https://wheres.coffee/fr/belgique/liege/balio-hors-chateau/');
    expect(c.photos[0].url).toMatch(/^\/media\/cafes\/x\/1\.webp\?v=/);
    expect(c.photos[0].thumb).toContain('.w320.webp');
    expect(c.photos[0].large).toContain('.w1080.webp');
    expect(c.tags).toEqual([{ tag: 'specialty', label: 'Café de spécialité' }, { tag: 'inconnu', label: 'inconnu' }]);
    expect(c.specialties).toEqual(['café de spécialité', 'cookies']); // comme « On y trouve » : ni service ni anglais
    expect(c.description).toBe('Un comptoir\u202F: du bon café\u202F!');
    expect(c.hoursVerifiedAt).toBe('2026-05-02T00:00:00.000Z');
    expect(c.menu).toEqual({ priced: true, delivery: false, sections: [{ name: 'Le matin', detail: '8\u00a0h\u00a030 à 11\u00a0h\u00a030', items: [{ name: 'Espresso', price: 2.8, note: 'origine du mois' }, { name: 'Filtre', price: null, note: null }] }] });
  });

  it('libellé d’un attribut : celui de la pastille de la fiche (AttrChip), pas celui du filtre', () => {
    expect(build({ tags: ['chiens', 'teletravail'] }).cafe.tags).toEqual([{ tag: 'chiens', label: 'Chiens admis' }, { tag: 'teletravail', label: 'Wi-Fi annoncé' }]);
  });

  it('nom avec antenne entre parenthèses, et sans', () => {
    expect(build().cafe).toMatchObject({ name: 'Baliô Café (rue Hors-Château)', shortName: 'Baliô Café', branch: 'rue Hors-Château' });
    expect(build({ name: 'Kawa' }).cafe).toMatchObject({ name: 'Kawa', shortName: 'Kawa', branch: null });
  });

  describe('open : les cinq états, mots de la fiche web', () => {
    it('open', () => expect(build().cafe.open).toEqual({ state: 'open', lead: 'Ouvert', rest: 'jusqu’à 18\u202Fh' }));
    it('open, bientôt fermé', () => expect(build({}, at('17:48')).cafe.open).toEqual({ state: 'open', lead: 'Ouvert', rest: 'Ferme dans 12 min' }));
    it('closed, avec la reprise', () => expect(build({}, at('20:00')).cafe.open).toEqual({ state: 'closed', lead: 'Fermé', rest: 'Rouvre demain à 8\u202Fh\u202F30' }));
    it('closed par une annonce du jour, qui passe avant les horaires', () => {
      const x = [{ date: '2026-06-10', closed: true, opens: null, closes: null, note: null, source: null }];
      expect(build({ exceptions: x }).cafe.open).toEqual({ state: 'closed', lead: 'Fermé', rest: 'Rouvre demain à 8\u202Fh\u202F30' });
    });
    it('le fuseau de Bruxelles décide, pas l’heure UTC', () => {
      expect(build({}, new Date('2026-06-10T06:15:00Z')).cafe.open.state).toBe('closed'); // 8 h 15 à Bruxelles
      expect(build({}, new Date('2026-06-10T06:45:00Z')).cafe.open.state).toBe('open'); // 8 h 45
    });
    it('unsure : sans horaires', () => expect(build({ hours: [], hoursVerifiedAt: null, hoursSource: null }).cafe.open).toEqual({ state: 'unsure', lead: 'Horaires à confirmer', rest: null }));
    it('unsure : férié sans annonce du café', () => {
      const all = [0, 1, 2, 3, 4, 5, 6].map((weekday) => ({ weekday, opens: '08:30', closes: '18:00' }));
      expect(build({ hours: all }, new Date('2026-12-25T10:00:00+01:00')).cafe.open.state).toBe('unsure');
    });
    it('temp_closed', () => expect(build({ status: 'temp_closed' }).cafe).toMatchObject({ status: 'temp_closed', open: { state: 'temp_closed', lead: 'Temporairement fermé', rest: 'Vérifie qu’il a rouvert avant de te déplacer.' } }));
    it('closed_for_good', () => expect(build({ status: 'closed' }).cafe).toMatchObject({ status: 'closed', open: { state: 'closed_for_good', lead: 'Définitivement fermé', rest: 'Cette fiche reste en ligne pour mémoire.' } }));
  });

  it('café sans photo, sans menu, sans horaires : listes vides et null, jamais de champ absent', () => {
    const full = build().cafe;
    const bare = build({ photo: null, photos: [], menu: null, hours: [], hoursVerifiedAt: null, hoursSource: null, exceptions: [], quartier: null, postalCode: null, editorialFr: null, priceNote: null, website: null, instagram: null, phone: null, tags: [], specialties: [] }).cafe;
    expect(Object.keys(bare)).toEqual(Object.keys(full));
    expect(bare).toMatchObject({ photos: [], menu: null, hours: [], hoursVerifiedAt: null, exceptions: [], quartier: null, description: null, priceNote: null, tags: [], specialties: [],
      links: { website: null, instagram: null, facebook: null, phone: null }, open: { state: 'unsure' } });
  });

  it('menu sans aucun prix : priced est faux', () => {
    const menu = { source_url: 'https://x.example', source_type: 'site' as const, retrieved_at: '2026-05-01', sections: [{ name: 'Boissons', items: [{ name: 'Filtre', price: null, note: null }] }] };
    expect(build({ menu }).cafe.menu).toEqual({ priced: false, delivery: false, sections: [{ name: 'Boissons', detail: null, items: [{ name: 'Filtre', price: null, note: null }] }] });
    expect(build({ menu: { ...menu, source_type: 'livraison' } }).cafe.menu?.delivery).toBe(true); // « Prix en livraison. » sur la fiche
  });

  it('sticker : seulement pour un café partenaire, en PNG et en chemin relatif', () => {
    expect(build().cafe.sticker).toBeNull();
    expect(build({ id: PARTNER_STICKERS[0].cafeId }).cafe.sticker).toEqual({ url: '/brand/stickers/png/partenaires/sticker-yoshclub.png' });
  });

  it('rien de privé : ni source interne, ni identifiant Google, ni auteur, ni clé de stockage brute', () => {
    const json = JSON.stringify(build({ id: PARTNER_STICKERS[0].cafeId }));
    for (const secret of ['ChIJ-google-place-id', 'placeId', 'osm.example', 'coordsSource', 'balio.example/horaires', 'hoursSource', 'sources', 'sourceUrl', 'instagram.com/p/', 'source_url', 'balio.example/carte',
      'editorialAuthor', 'La rédaction', 'badges', 'verifiedAt":', 'updatedAt', 'retrievedAt', 'partenaire-yosh-club', 'user', 'email', 'visits']) expect(json, secret).not.toContain(secret);
  });
});
