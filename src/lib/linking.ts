// Maillage interne : source unique du graphe pays → ville → pages thématiques et quartier → cafés, + voisins et « même esprit ».
// Alimente la fiche café, le JSON-LD, le sitemap, /llms.txt, /llms-full.txt et /maillage.json. Aucune donnée Google ici.
import { and, asc, eq, inArray } from 'drizzle-orm';
import { chunks, type Db } from '../db/client';
import { cafes, cities, countries, fieldSources, openingHours } from '../db/schema';
import { ENVIES, LISTED_STATUS, cityFacts, enviesFor, getCity, listPublishedCafes, served } from '../domain/cafes';
import { haversineMeters } from './geo';
import { cityPages, type HourRow } from './themes';

export interface LinkCafe { id: string; slug: string; lat: number; lon: number; tags: string[] }
export type Envie = (typeof ENVIES)[number];

/** Les `n` cafés les plus proches à vol d'oiseau (hors le café lui-même). */
export function nearbyOf<T extends LinkCafe>(cafe: LinkCafe, all: T[], n = 3) {
  return all.filter((c) => c.id !== cafe.id)
    .map((c) => ({ cafe: c, meters: haversineMeters(cafe, c) }))
    .sort((a, b) => a.meters - b.meters)
    .slice(0, n);
}

/** Cafés qui partagent au moins une envie : le plus d'envies communes d'abord, puis le plus proche. */
export function sameSpiritOf<T extends LinkCafe>(cafe: LinkCafe, all: T[], n = 3, exclude: ReadonlySet<string> = new Set()) {
  const mine = ENVIES.filter((e) => cafe.tags.includes(e.tag));
  return all.filter((c) => c.id !== cafe.id && !exclude.has(c.id))
    .map((c) => ({ cafe: c, envies: mine.filter((e) => c.tags.includes(e.tag)), meters: haversineMeters(cafe, c) }))
    .filter((x) => x.envies.length > 0)
    .sort((a, b) => b.envies.length - a.envies.length || a.meters - b.meters)
    .slice(0, n);
}

/** Liens d'une fiche : « autour de ce café » puis « dans le même esprit », sans doublon entre les deux. */
export function cafeLinks<T extends LinkCafe>(cafe: LinkCafe, all: T[]) {
  const nearby = nearbyOf(cafe, all);
  return { nearby, spirit: sameSpiritOf(cafe, all, 3, new Set(nearby.map((x) => x.cafe.id))) };
}

// ── Graphe complet ──────────────────────────────────────────────────────────────

export interface LinkRow {
  id: string; slug: string; name: string; address: string; postalCode: string | null; quartier: string | null;
  lat: number; lon: number; tags: string[]; specialties: string[]; status: string; editorialFr: string | null; updatedAt: Date;
  citySlug: string; cityName: string; cityUpdatedAt: Date; countrySlug: string; countryName: string;
}
export interface GraphCafe extends LinkRow { path: string; cityPath: string; envies: string[]; nearby: string[]; spirit: string[] }
export interface GraphCity {
  slug: string; name: string; path: string; countrySlug: string; countryName: string; lastmod: Date; cafes: GraphCafe[];
  envies: { slug: string; title: string; blurb: string; path: string; cafes: GraphCafe[] }[];
  /** path : seulement si le quartier a sa page (au moins 3 cafés). */
  quartiers: { name: string; path?: string; cafes: GraphCafe[] }[];
  /** Pages thématiques et quartier qui existent (src/lib/themes.ts) : sitemap, llms.txt, maillage.json. */
  pages: { kind: 'cafes' | 'quartier'; slug: string; label: string; h1: string; path: string; cafes: GraphCafe[] }[];
}
export interface Graph { countries: { slug: string; name: string; cities: GraphCity[] }[]; cities: GraphCity[]; cafes: GraphCafe[] }

const listed = (s: string) => (LISTED_STATUS as readonly string[]).includes(s);
const byName = <T extends { name: string }>(a: T, b: T) => a.name.localeCompare(b.name, 'fr');

/** Construit le graphe à partir des lignes (déjà filtrées en SQL ; refiltrées ici : jamais de brouillon ni de fiche fermée). */
export function buildGraph(rows: LinkRow[], hours: HourRow[] = [], lang = 'fr'): Graph {
  const groups = new Map<string, LinkRow[]>();
  for (const r of rows.filter((r) => listed(r.status))) {
    const k = `${r.countrySlug}/${r.citySlug}`;
    groups.set(k, [...(groups.get(k) ?? []), r]);
  }
  const cityList: GraphCity[] = [...groups.values()].map((list) => {
    const first = list[0];
    const path = `/${lang}/${first.countrySlug}/${first.citySlug}/`;
    const nodes: GraphCafe[] = list.sort(byName).map((r) => ({ ...r, path: `${path}${r.slug}/`, cityPath: path, envies: [], nearby: [], spirit: [] }));
    const at = new Map(nodes.map((c) => [c.id, c]));
    for (const c of nodes) {
      const { nearby, spirit } = cafeLinks(c, nodes);
      c.nearby = nearby.map((x) => x.cafe.path);
      c.spirit = spirit.map((x) => x.cafe.path);
    }
    const pages = cityPages({ slug: first.citySlug, name: first.cityName, verified: [first.cityUpdatedAt] }, nodes, hours)
      .map((p) => ({ kind: p.kind, slug: p.slug, tag: p.tag, label: p.label, h1: p.h1, path: `${path}${p.path}`, cafes: p.cafes.map((x) => x.cafe) }));
    // Une envie et sa page thématique partagent le tag et le seuil : chaque envie a donc sa vraie URL (plus une ancre).
    const envies = enviesFor(nodes).map((e) => ({ slug: e.slug, title: e.title, blurb: e.blurb, path: pages.find((p) => p.tag === e.tag)!.path, cafes: e.cafes }));
    for (const e of envies) for (const c of e.cafes) at.get(c.id)!.envies.push(e.slug);
    const q = new Map<string, GraphCafe[]>();
    for (const c of nodes) if (c.quartier) q.set(c.quartier, [...(q.get(c.quartier) ?? []), c]);
    return {
      slug: first.citySlug, name: first.cityName, path, countrySlug: first.countrySlug, countryName: first.countryName,
      lastmod: new Date(Math.max(first.cityUpdatedAt.getTime(), ...nodes.map((c) => c.updatedAt.getTime()))),
      cafes: nodes, envies, pages,
      quartiers: [...q].map(([name, cs]) => ({ name, path: pages.find((p) => p.kind === 'quartier' && p.label === name)?.path, cafes: cs })).sort(byName),
    };
  }).sort(byName);
  const countryMap = new Map<string, Graph['countries'][number]>();
  for (const c of cityList) {
    const co = countryMap.get(c.countrySlug) ?? { slug: c.countrySlug, name: c.countryName, cities: [] };
    co.cities.push(c);
    countryMap.set(c.countrySlug, co);
  }
  return { countries: [...countryMap.values()].sort(byName), cities: cityList, cafes: cityList.flatMap((c) => c.cafes) };
}

/** Lit la D1 : villes et pays publiés, cafés listés (published, temp_closed), et leurs horaires (page « ouvert le dimanche »). */
export async function loadGraph(db: Db): Promise<Graph> {
  const hours = db.select({ cafeId: openingHours.cafeId, weekday: openingHours.weekday, opens: openingHours.opens, closes: openingHours.closes, verifiedAt: openingHours.verifiedAt }).from(openingHours);
  const rows = await db.select({
    id: cafes.id, slug: cafes.slug, name: cafes.name, address: cafes.address, postalCode: cafes.postalCode, quartier: cafes.quartier,
    lat: cafes.lat, lon: cafes.lon, tags: cafes.tags, specialties: cafes.specialties, status: cafes.status,
    editorialFr: cafes.editorialFr, updatedAt: cafes.updatedAt,
    citySlug: cities.slug, cityName: cities.nameFr, cityUpdatedAt: cities.updatedAt, countrySlug: countries.slug, countryName: countries.nameFr,
  }).from(cafes)
    .innerJoin(cities, eq(cities.id, cafes.cityId))
    .innerJoin(countries, eq(countries.id, cities.countryId))
    .where(and(inArray(cafes.status, [...LISTED_STATUS]), eq(cities.status, 'published'), eq(countries.status, 'published')))
    .orderBy(asc(cafes.name));
  return buildGraph(rows, await hours);
}

/** Une ville, ses cafés listés, leurs faits et les pages thématiques et quartier qui existent : commun à la page ville et à ces pages. */
export async function loadCityPages(db: Db, pays: string, ville: string) {
  const city = await getCity(db, pays, ville);
  if (!city) return null;
  const [list, facts] = await Promise.all([listPublishedCafes(db, { citySlug: city.slug }), cityFacts(db, city.id)]);
  const verified = facts.rows.flatMap((r) => r.verifiedAt ?? []);
  const ctx = { slug: city.slug, name: city.nameFr, verified: verified.length ? verified : [city.updatedAt] };
  const menus = new Map(facts.rows.flatMap((r) => (r.menu ? [[r.id, r.menu] as const] : [])));
  return { city, ctx, cafes: list, menus, facts: new Map(facts.rows.map((r) => [r.id, r])), pages: cityPages(ctx, list, facts.hours, menus) };
}

/** Sources citées par café (sans aucune source Google). */
export async function loadSources(db: Db, ids: string[]): Promise<Map<string, { url: string; type: string }[]>> {
  const map = new Map<string, { url: string; type: string }[]>();
  const rows = (await Promise.all(chunks(ids).map((part) => db.select().from(fieldSources).where(inArray(fieldSources.cafeId, part))))).flat();
  for (const s of rows) {
    if (/google\./i.test(s.sourceUrl)) continue;
    const list = map.get(s.cafeId) ?? [];
    if (!list.some((x) => x.url === s.sourceUrl)) list.push({ url: s.sourceUrl, type: s.sourceType });
    map.set(s.cafeId, list);
  }
  return map;
}

/** Première phrase de la rédaction, sinon une ligne factuelle tirée de l'adresse et des spécialités. */
export function factLine(c: Pick<LinkRow, 'editorialFr' | 'address' | 'specialties'>): string {
  const first = c.editorialFr?.trim().match(/^.+?[.!?](?=\s|$)/s)?.[0] ?? c.editorialFr?.trim();
  if (first) return first.replace(/\s+/g, ' ');
  return [c.address, served(c.specialties).slice(0, 3).join(', ')].filter(Boolean).join(' · ');
}

const day = (d: Date) => d.toISOString().slice(0, 10);

/** Version publique (URL absolues, sans cycle) servie par /maillage.json. */
export function graphJson(g: Graph, site: URL | string) {
  const u = (p: string) => new URL(p, site).href;
  return {
    site: u('/'),
    countries: g.countries.map((co) => ({ slug: co.slug, name: co.name, cities: co.cities.map((c) => u(c.path)) })),
    cities: g.cities.map((c) => ({
      name: c.name, url: u(c.path), country: c.countrySlug, lastmod: day(c.lastmod), cafes: c.cafes.map((x) => u(x.path)),
      envies: c.envies.map((e) => ({ slug: e.slug, title: e.title, url: u(e.path), cafes: e.cafes.map((x) => u(x.path)) })),
      quartiers: c.quartiers.map((q) => ({ name: q.name, url: q.path && u(q.path), cafes: q.cafes.map((x) => u(x.path)) })),
      pages: c.pages.map((p) => ({ kind: p.kind, title: p.h1, url: u(p.path), cafes: p.cafes.map((x) => u(x.path)) })),
    })),
    cafes: g.cafes.map((c) => ({
      name: c.name, url: u(c.path), city: u(c.cityPath), quartier: c.quartier, status: c.status, lastmod: day(c.updatedAt),
      envies: c.envies, nearby: c.nearby.map(u), sameSpirit: c.spirit.map(u),
    })),
  };
}
