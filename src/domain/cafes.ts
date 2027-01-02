// Requêtes publiques : villes et cafés visibles. Aucune donnée Google ici.
import { tight } from '../lib/hours';
import { isOpen, lieuDe, local, opensOn, plus, statusAt, TEMP_CLOSED, TOMORROW_TAG, type Times } from '../lib/open-status';
import { and, asc, eq, gte, inArray } from 'drizzle-orm';
import { chunks, type Db } from '../db/client';
import { cafeBadges, popularCafeIds, type CafeBadge } from './cafe-badges';
import { feries } from '../lib/jours-feries';
import { type CafeMenu, cafeMedia, cafes, cities, countries, fieldSources, openingExceptions, openingHours, placeLinks, visits } from '../db/schema';

/** Statuts listés (guide, explore, API). Une fiche `closed` reste consultable par URL mais sort des listes. */
export const LISTED_STATUS = ['published', 'temp_closed'] as const;
/** Statuts dont la fiche répond (404 sinon). */
export const VISIBLE_STATUS = ['published', 'temp_closed', 'closed'] as const;

export interface Photo { key: string; alt: string; author: string; platform: string; sourceUrl: string; retrievedAt: Date; focal?: { x: number; y: number }; /** Une photo de Quentin : elle passe devant à la une. */ maison?: true }

export interface CafeSummary {
  id: string; slug: string; name: string; address: string; postalCode: string | null;
  lat: number; lon: number; quartier: string | null; tags: string[]; specialties: string[];
  status: (typeof cafes.$inferSelect)['status'];
  /** Fiche publiée sans date de vérification : bandeau « Informations à confirmer ». */
  toConfirm: boolean;
  citySlug: string; cityName: string; countrySlug: string;
  /** Fuseau IANA de sa ville : ses horaires et ses jours s'y lisent. */
  timezone: string;
  photo: Photo | null;
  /** Badges éditoriaux vrais, par priorité (une carte n'affiche que le premier). Absent sur un résumé reconstruit hors guide. */
  badges?: CafeBadge[];
}

export interface CafeDetail extends CafeSummary {
  website: string | null; instagram: string | null; facebook: string | null; phone: string | null;
  priceNote: string | null; editorialFr: string | null; editorialAuthor: string | null; menu: CafeMenu | null;
  coordsSource: string | null; verifiedAt: Date | null; updatedAt: Date;
  photos: Photo[];
  hours: { weekday: number; opens: string; closes: string }[];
  hoursSource: { url: string; verifiedAt: Date } | null;
  /** La vérification la plus ancienne de la semaine : un seul jour corrigé ne rajeunit pas les autres. */
  hoursVerifiedAt: Date | null;
  /** `source` : l'annonce publique du café quand elle existe (jamais « owner » ni notre page méthode). */
  exceptions: { date: string; closed: boolean; opens: string | null; closes: string | null; note: string | null; source: string | null }[];
  sources: { field: string; url: string; type: string; verifiedAt: Date }[];
  placeId: string | null;
}

export interface City {
  id: string; slug: string; nameFr: string; lat: number; lon: number;
  introFr: string | null; methodFr: string | null; updatedAt: Date;
  countrySlug: string; countryName: string; timezone: string;
}

/** Typographie française : espace fine insécable avant ; : ! ? (évite « ; » en début de ligne). */
export const frTypo = (s: string) => tight(s).replace(/ ([;:!?»])/g, '\u202F$1').replace(/« /g, '«\u202F').replace(/(\d) (?=\p{L}|%|€)/gu, '$1\u00A0') // et « 38 adresses », « 3 km » insécables
  .replace(/([cdjlmnst]|qu)'(?=[aeiouyhàâéèêîôûœ])/giu, '$1’'); // apostrophe de l'élision, comme dans l'interface ; « Sam's » et « Where's » gardent la leur

/** Téléphone belge lisible : « +32 496 71 44 98 » (mobile), « +32 4 223 02 32 » (Liège). Une autre forme reste telle quelle. */
export function formatPhone(p: string): string {
  const d = p.replace(/[\s./-]/g, '');
  const m = /^\+32(4[5-9]\d)(\d{2})(\d{2})(\d{2})$/.exec(d) ?? /^\+32(4)(\d{3})(\d{2})(\d{2})$/.exec(d);
  return m ? `+32 ${m.slice(1).join(' ')}` : p;
}

/** Minuscules sans accents, pour la recherche. */
export const fold = (s: string) => s.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase().trim();
/** Adresse et badge d'un quartier. « Le Carré » garde ceux de l'ancien « Centre / Carré » (`centre-carre`) : ni le lien ni l'identifiant du sticker ne changent. */
export const quartierSlug = (name: string) => { const s = fold(name).replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, ''); return s === 'le-carre' ? 'centre-carre' : s; };

const summaryCols = {
  id: cafes.id, slug: cafes.slug, name: cafes.name, address: cafes.address, postalCode: cafes.postalCode,
  lat: cafes.lat, lon: cafes.lon, quartier: cafes.quartier, tags: cafes.tags, specialties: cafes.specialties, status: cafes.status,
  verifiedAt: cafes.verifiedAt, guidePublishedAt: cafes.guidePublishedAt, institutionAt: cafes.institutionAt,
  citySlug: cities.slug, cityName: cities.nameFr, countrySlug: countries.slug, timezone: cities.timezone,
};

export async function photosFor(db: Db, ids: string[]): Promise<Map<string, Photo[]>> {
  const map = new Map<string, Photo[]>();
  if (!ids.length) return map;
  // Toutes les photos d'un café sont dans le même paquet : l'ordre par position reste juste.
  const rows = (await Promise.all(chunks(ids).map((part) => db.select().from(cafeMedia)
    .where(and(inArray(cafeMedia.cafeId, part), eq(cafeMedia.status, 'active')))
    .orderBy(asc(cafeMedia.position), asc(cafeMedia.id))))).flat();
  for (const m of rows) {
    const list = map.get(m.cafeId) ?? [];
    list.push({ key: m.r2Key, alt: m.altFr ?? '', author: m.author, platform: m.platform, sourceUrl: m.sourceUrl, retrievedAt: m.retrievedAt, ...(m.focalX === null || m.focalY === null ? {} : { focal: { x: m.focalX, y: m.focalY } }), ...(m.rights === 'quentin' ? { maison: true as const } : {}) });
    map.set(m.cafeId, list);
  }
  return map;
}

/** URL publique d'une photo (servie depuis R2 par src/pages/media/[...key].ts). */
/** Largeurs des variantes générées dans R2 par scripts/ops/media-variants.ts (`<clé>.w320.webp`…). */
export const PHOTO_WIDTHS = [320, 480, 640, 1080] as const;
export const variantKey = (key: string, w: number) => key.replace(/\.webp$/, `.w${w}.webp`);
/** Variante de partage (aperçu d'un lien) : carte 1200 × 630 composée par scripts/ops/media-variants.ts, en JPEG parce que tous les aperçus ne lisent pas le WebP. */
export const OG_SIZE = { width: 1200, height: 630 };
export const ogKey = (key: string, focal?: Photo['focal']) => key.replace(/\.webp$/, `${focal ? `.f${pct(focal.x)}-${pct(focal.y)}` : ''}.og.jpg`);
const pct = (v: number) => Math.round(v * 100);
/** Style d'une photo recadrée par la page : garde son point important dans le cadre. */
export const focus = (p: Photo) => (p.focal ? `object-position: ${pct(p.focal.x)}% ${pct(p.focal.y)}%` : undefined);
/** `w` : variante redimensionnée, ou `'og'` pour celle de partage (sinon l'original). `?v=` (date du relevé) versionne l'URL : cache immuable. */
export const photoUrl = (p: Photo, w?: (typeof PHOTO_WIDTHS)[number] | 'og') => `/media/${w === 'og' ? ogKey(p.key, p.focal) : w ? variantKey(p.key, w) : p.key}?v=${(p.retrievedAt.getTime() / 1000).toString(36)}`;
export const photoSrcset = (p: Photo) => PHOTO_WIDTHS.map((w) => `${photoUrl(p, w)} ${w}w`).join(', ');

/** Filtres de liste, en mémoire : tous les tags demandés, et la recherche dans le nom, l'adresse ou le quartier. */
export const matchesFilters = (c: { name: string; address: string; quartier: string | null; tags: string[] }, tags: string[], q: string) =>
  tags.filter(Boolean).every((t) => c.tags.includes(t)) && (!q || fold(`${c.name} ${c.address} ${c.quartier ?? ''}`).includes(fold(q)));

/** Les cafés listés, sans photos ni badges : une requête. */
export const listedCafes = (db: Db, citySlug?: string) => db.select(summaryCols).from(cafes)
    .innerJoin(cities, eq(cities.id, cafes.cityId))
    .innerJoin(countries, eq(countries.id, cities.countryId))
    .where(and(
      inArray(cafes.status, [...LISTED_STATUS]),
      eq(cities.status, 'published'),
      citySlug ? eq(cities.slug, citySlug) : undefined,
    ))
    .orderBy(asc(cafes.name));

export async function listPublishedCafes(db: Db, opts: { citySlug?: string; tags?: string[]; q?: string } = {}): Promise<CafeSummary[]> {
  const rows = await listedCafes(db, opts.citySlug);
  // shortcut: filtres tags/q en mémoire (quelques dizaines de cafés par ville) ; passer en SQL (json_each, colonne normalisée) au-delà de ~500.
  const kept = rows.filter((r) => matchesFilters(r, opts.tags ?? [], opts.q ?? ''));
  const now = new Date();
  const [photos, popular] = await Promise.all([photosFor(db, kept.map((r) => r.id)), popularCafeIds(db, now)]);
  return kept.map(({ verifiedAt, guidePublishedAt, institutionAt, ...r }) => ({
    ...r, toConfirm: verifiedAt === null, photo: photos.get(r.id)?.[0] ?? null,
    badges: cafeBadges({ guidePublishedAt, institutionAt }, popular.has(r.id), now),
  }));
}

/** Horaires et exceptions approuvées de tous les cafés, par id : l'app calcule elle-même ce qui est ouvert (mobile/ios/App/Shared/Cafes.swift). */
export async function openingTimes(db: Db, now = new Date()) {
  // Dès la veille : un café ouvert jusqu'à 2 h du matin dépend encore du jour d'avant.
  const since = new Date(now.getTime() - 2 * 864e5).toISOString().slice(0, 10);
  const [hours, exceptions] = await Promise.all([
    db.select({ cafeId: openingHours.cafeId, weekday: openingHours.weekday, opens: openingHours.opens, closes: openingHours.closes }).from(openingHours),
    db.select({ cafeId: openingExceptions.cafeId, date: openingExceptions.date, closed: openingExceptions.closed, opens: openingExceptions.opens, closes: openingExceptions.closes })
      .from(openingExceptions).where(and(eq(openingExceptions.status, 'approved'), gte(openingExceptions.date, since))),
  ]);
  const of = <T extends { cafeId: string }>(rows: T[], id: string) => rows.filter((r) => r.cafeId === id).map(({ cafeId: _, ...r }) => r);
  return (id: string) => ({ hours: of(hours, id), exceptions: of(exceptions, id) });
}

/** Ce que l'app reçoit (/api/cafes.json). Un férié proche, sans annonce du café un jour où il ouvre d'habitude, y devient une date sans ouverture
 *  établie : Cafes.swift retomberait sinon sur les horaires habituels, et un correctif natif attendrait un build. Le web, lui, lit `openings` et dit « à confirmer ». `pays` : celui du café, chacun ses fériés. */
export function appTimes<H extends { weekday: number }, X extends { date: string }>(t: { hours: H[]; exceptions: X[] }, now = new Date(), pays?: string) {
  // Mêmes bornes basses qu'openingTimes (la nuit qui suit un férié en dépend) ; 30 jours devant, pour la liste gardée hors ligne.
  const day = (n: number) => new Date(now.getTime() + n * 864e5).toISOString().slice(0, 10), since = day(-2), until = day(30), year = +since.slice(0, 4);
  const unsure = [...feries(year, pays), ...feries(year + 1, pays)].map(([d]) => d).filter((d) => d >= since && d <= until
    && !t.exceptions.some((e) => e.date === d) && t.hours.some((h) => h.weekday === (new Date(`${d}T12:00:00Z`).getUTCDay() + 6) % 7));
  return { hours: t.hours, exceptions: [...t.exceptions, ...unsure.map((date) => ({ date, closed: true, opens: null, closes: null, unconfirmed: true }))] };
}

/** L'annonce publique du café, ou null : jamais « owner » ni notre page méthode. */
export const publicSource = (source: string) => (/^https:\/\/(?!wheres\.coffee\/)/.test(source) && URL.canParse(source) ? source : null);

/** Annonces publiques des jours particuliers validés d'une date, par café : la preuve affichée à côté d'un horaire annoncé. Une seule requête. */
export async function announcedOn(db: Db, day: string) {
  const rows = await db.select({ cafeId: openingExceptions.cafeId, source: openingExceptions.source }).from(openingExceptions)
    .where(and(eq(openingExceptions.status, 'approved'), eq(openingExceptions.date, day)));
  return new Map(rows.flatMap((r) => { const url = publicSource(r.source); return url ? [[r.cafeId, url] as const] : []; }));
}

/** Ouverture de tous les cafés, lue en une fois. `times` : ce que le téléphone reçoit pour recalculer seul ; null si le café est fermé pour un temps.
 *  `tags` : les attributs du café, plus « ouvert » (il ouvre ce jour), « maintenant » et « demain ». Ceux-là se filtrent mais ne s'affichent jamais parmi ses pictos.
 *  Tout se lit au jour et à l'heure de la ville du café. */
type Lieu = Pick<CafeSummary, 'timezone' | 'countrySlug'>;
export async function openings(db: Db, now = new Date()) {
  const read = await openingTimes(db, now), memo = new Map<string, Times>();
  const all = (c: Pick<CafeSummary, 'id'> & Lieu) => memo.get(c.id) ?? memo.set(c.id, packTimes(read(c.id), c)).get(c.id)!;
  const times = (c: Pick<CafeSummary, 'id' | 'status'> & Lieu) => (c.status === 'published' ? all(c) : null);
  const status = (c: Pick<CafeSummary, 'id' | 'status'> & Lieu) => { const t = times(c); return t ? statusAt(t, now) : TEMP_CLOSED; };
  return {
    times, status,
    tags: (c: Pick<CafeSummary, 'id' | 'status' | 'tags'> & Lieu) => { const t = times(c), { day } = local(now, c.timezone); return t ? [...c.tags, ...(opensOn(t, day) ? [OPEN_TAG] : []), ...(isOpen(statusAt(t, now)) ? [NOW_TAG] : []), ...(opensOn(t, plus(day, 1)) ? [TOMORROW_TAG] : [])] : c.tags; },
  };
}
/** Horaires d'un café dans la forme que lit lib/open-status, au rendu comme sur le téléphone. `lieu` : la ville du café, qui donne le fuseau et les fériés. */
export const packTimes = (t: { hours: { weekday: number; opens: string; closes: string }[]; exceptions: { date: string; closed: boolean; opens: string | null; closes: string | null }[] }, lieu: Lieu): Times => ({ h: t.hours.map((h) => [h.weekday, h.opens, h.closes]), x: t.exceptions.map((e) => (e.closed ? [e.date, '', ''] : [e.date, e.opens, e.closes])), ...lieuDe(lieu) });
export const OPEN_TAG = 'ouvert', NOW_TAG = 'maintenant';

export async function getCity(db: Db, countrySlug: string, citySlug: string): Promise<City | null> {
  const r = await db.select({
    id: cities.id, slug: cities.slug, nameFr: cities.nameFr, lat: cities.lat, lon: cities.lon,
    introFr: cities.introFr, methodFr: cities.methodFr, updatedAt: cities.updatedAt,
    countrySlug: countries.slug, countryName: countries.nameFr, timezone: cities.timezone,
  }).from(cities).innerJoin(countries, eq(countries.id, cities.countryId))
    .where(and(eq(countries.slug, countrySlug), eq(cities.slug, citySlug), eq(cities.status, 'published'), eq(countries.status, 'published')))
    .get();
  return r ?? null;
}

/** Faits par café listé d'une ville, pour les pages ville, thème et quartier : texte, carte relevée, dates, horaires. */
export async function cityFacts(db: Db, cityId: string) {
  const listed = and(eq(cafes.cityId, cityId), inArray(cafes.status, [...LISTED_STATUS]));
  const [rows, hours] = await Promise.all([
    db.select({ id: cafes.id, editorialFr: cafes.editorialFr, menu: cafes.menu, verifiedAt: cafes.verifiedAt, updatedAt: cafes.updatedAt }).from(cafes).where(listed),
    db.select({ cafeId: openingHours.cafeId, weekday: openingHours.weekday, opens: openingHours.opens, closes: openingHours.closes, verifiedAt: openingHours.verifiedAt })
      .from(openingHours).innerJoin(cafes, eq(cafes.id, openingHours.cafeId)).where(listed),
  ]);
  return { rows, hours };
}

/** Le jour qu'il est dans la ville d'un café (AAAA-MM-JJ). Café inconnu : celui de Bruxelles, la suite de la requête le refuse. */
export async function jourDuCafe(db: Db, cafeId: string, now = new Date()) {
  const r = await db.select({ timezone: cities.timezone }).from(cafes).innerJoin(cities, eq(cities.id, cafes.cityId)).where(eq(cafes.id, cafeId)).get();
  return local(now, r?.timezone).day;
}

/** Villes publiées (accueil). */
export function listCities(db: Db) {
  return db.select({ slug: cities.slug, nameFr: cities.nameFr, countrySlug: countries.slug, countryName: countries.nameFr })
    .from(cities).innerJoin(countries, eq(countries.id, cities.countryId))
    .where(and(eq(cities.status, 'published'), eq(countries.status, 'published')))
    .orderBy(asc(cities.nameFr));
}

/** Fiche café : seulement published / temp_closed / closed, sinon null (→ 404). */
export async function getCafe(db: Db, citySlug: string, cafeSlug: string): Promise<CafeDetail | null> {
  const r = await db.select({
    ...summaryCols, website: cafes.website, instagram: cafes.instagram, facebook: cafes.facebook, phone: cafes.phone,
    priceNote: cafes.priceNote, editorialFr: cafes.editorialFr, editorialAuthor: cafes.editorialAuthor, menu: cafes.menu,
    coordsSource: cafes.coordsSource, updatedAt: cafes.updatedAt,
  }).from(cafes)
    .innerJoin(cities, eq(cities.id, cafes.cityId))
    .innerJoin(countries, eq(countries.id, cities.countryId))
    .where(and(eq(cities.slug, citySlug), eq(cafes.slug, cafeSlug), inArray(cafes.status, [...VISIBLE_STATUS]), eq(cities.status, 'published')))
    .get();
  if (!r) return null;

  const now = new Date();
  const today = local(now, r.timezone).day;
  const [photos, hours, sources, exceptions, link, popular] = await Promise.all([
    photosFor(db, [r.id]),
    db.select().from(openingHours).where(eq(openingHours.cafeId, r.id)).orderBy(asc(openingHours.weekday), asc(openingHours.opens)),
    db.select().from(fieldSources).where(eq(fieldSources.cafeId, r.id)),
    db.select().from(openingExceptions).where(and(eq(openingExceptions.cafeId, r.id), eq(openingExceptions.status, 'approved'))).orderBy(asc(openingExceptions.date)),
    db.select({ placeId: placeLinks.placeId }).from(placeLinks).where(and(eq(placeLinks.cafeId, r.id), eq(placeLinks.matchStatus, 'confirmed'))).get(),
    popularCafeIds(db, now),
  ]);
  const hs = sources.filter((s) => s.field === 'horaires').sort((a, b) => +b.verifiedAt - +a.verifiedAt)[0] ?? (hours[0] ? { sourceUrl: hours[0].source, verifiedAt: hours[0].verifiedAt } : null);
  const list = photos.get(r.id) ?? [];
  const { verifiedAt, guidePublishedAt, institutionAt, ...rest } = r;
  return {
    ...rest, verifiedAt, toConfirm: verifiedAt === null, photo: list[0] ?? null, photos: list,
    badges: cafeBadges({ guidePublishedAt, institutionAt }, popular.has(r.id), now),
    hours: hours.map(({ weekday, opens, closes }) => ({ weekday, opens, closes })),
    hoursVerifiedAt: hours.length ? new Date(Math.min(...hours.map((h) => +h.verifiedAt))) : null,
    hoursSource: hours.length && hs ? { url: hs.sourceUrl, verifiedAt: hs.verifiedAt } : null,
    exceptions: exceptions.filter((e) => e.date >= today).map(({ date, closed, opens, closes, note, source }) => ({ date, closed, opens, closes, note, source: publicSource(source) })),
    sources: sources.map((s) => ({ field: s.field, url: s.sourceUrl, type: s.sourceType, verifiedAt: s.verifiedAt })),
    placeId: link?.placeId ?? null,
  };
}

/** IDs des cafés visités par l'utilisateur (marqueurs « visité », filtre « Pas encore visités »). */
export async function visitedCafeIds(db: Db, userId: string): Promise<Set<string>> {
  const rows = await db.selectDistinct({ cafeId: visits.cafeId }).from(visits).where(eq(visits.userId, userId));
  return new Set(rows.map((r) => r.cafeId));
}

// ── Collections « par envie » (construites depuis les tags sourcés, sans badge) ──────────────

export const FILTER_TAGS: { tag: string; label: string }[] = [
  { tag: 'specialty', label: 'Café de spécialité' },
  { tag: 'torrefaction', label: 'Torréfie sur place' },
  { tag: 'matcha', label: 'Matcha' },
  { tag: 'brunch', label: 'Brunch' },
  { tag: 'patisserie', label: 'Pâtisserie' },
  { tag: 'terrasse', label: 'Terrasse' },
  // Le tag ne dit que le Wi-Fi annoncé par le lieu : l'accueil de qui travaille est la spécialité WORK_PLACE.
  { tag: 'teletravail', label: 'Wi-Fi annoncé' },
  { tag: 'filtre', label: 'Café filtre' },
  { tag: 'chiens', label: 'Chiens bienvenus' },
];
export const tagLabel = (t: string) => FILTER_TAGS.find((f) => f.tag === t)?.label ?? t;

// « On y trouve » : ce qui se boit ou se mange. Le genre du lieu et les services sont déjà dits par les pastilles et les infos pratiques.
const NOT_SERVED = new Set(['café', 'coffee shop', 'espresso bar', 'bar', 'bar à matcha', 'restaurant', 'torrefacteur', 'café littéraire', 'franchise The Coffee',
  'terrasse', 'télétravail', 'Wi-Fi', 'à emporter', 'vélo', 'musée', 'lego', 'boutique', 'boutique de mode', "livres d'occasion", 'commerce équitable']);
const SERVED_FR: Record<string, string> = { 'specialty coffee': 'café de spécialité', 'single origin': 'café d’origine unique', breakfast: 'petit-déjeuner' };
/** Spécialités affichées : sans les services ni le genre du lieu, l'anglais des relevés traduit, sans doublon. */
export const served = (specialties: string[]) => [...new Set(specialties.filter((s) => !NOT_SERVED.has(s)).map((s) => SERVED_FR[s] ?? s))];

export const ENVIES: { slug: string; tag: string; title: string; blurb: string }[] = [
  { slug: 'torrefie-sur-place', tag: 'torrefaction', title: 'Torréfié sur place', blurb: 'Des comptoirs qui torréfient eux-mêmes leurs grains.' },
  { slug: 'specialite', tag: 'specialty', title: 'Pour le café de spécialité', blurb: 'Origines affichées, extractions soignées.' },
  { slug: 'brunch', tag: 'brunch', title: 'Pour un brunch', blurb: 'Le café, et de quoi tenir jusqu’au soir.' },
  { slug: 'matcha', tag: 'matcha', title: 'Matcha & co', blurb: 'Pour les jours sans espresso.' },
  { slug: 'terrasse', tag: 'terrasse', title: 'Avec une terrasse', blurb: 'Terrasse mentionnée par le lieu ou la presse.' },
  { slug: 'travailler', tag: 'teletravail', title: 'Pour travailler', blurb: 'Le Wi-Fi annoncé, ou un lieu qui se présente comme un endroit où travailler.' },
];
/** Une envie n'est affichée qu'à partir de 3 cafés (sinon pas une vraie sélection). */
export const MIN_ENVIE = 3;

/** Spécialité posée quand un lieu se présente lui-même comme un endroit où travailler, ou qu'un membre le confirme (jamais affichée dans « On y trouve »). */
export const WORK_PLACE = 'télétravail';
type EnvieCafe = { tags: string[]; specialties?: string[] | null };
/** « Pour travailler » est plus large que le filtre « Wi-Fi annoncé » : Wi-Fi annoncé ou lieu où travailler. Les autres envies suivent leur tag. */
export const inEnvie = (slug: string, tag: string, c: EnvieCafe) => c.tags.includes(tag) || (slug === 'travailler' && Boolean(c.specialties?.includes(WORK_PLACE)));

export function enviesFor<T extends EnvieCafe>(list: T[]) {
  return ENVIES.map((e) => ({ ...e, cafes: list.filter((c) => inEnvie(e.slug, e.tag, c)) })).filter((e) => e.cafes.length >= MIN_ENVIE);
}

/** Sélection d'accueil d'une ville : les fiches avec photo d'abord, l'ordre reçu ensuite, en nombre pair (un impair laisserait une case vide). */
export function homePicks<T extends { photo?: unknown }>(list: T[], max = 8): T[] {
  const picks = [...list.filter((c) => c.photo), ...list.filter((c) => !c.photo)].slice(0, max);
  return picks.slice(0, picks.length - (picks.length % 2));
}

/** « Un café au hasard » : parmi les non visités s'il en reste, null si la ville est complète. */
export function pickRandomUnvisited<T extends { id: string }>(list: T[], visited: Set<string> = new Set(), rnd = Math.random): T | null {
  const pool = list.filter((c) => !visited.has(c.id));
  return pool.length ? pool[Math.floor(rnd() * pool.length)] : null;
}
