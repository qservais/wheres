// Pages « une URL par intention » d'une ville : thèmes (`cafes/<slug>/`) et quartiers (`quartier/<slug>/`).
// Résolveur pur : tout sort des données passées (tags, quartiers, coordonnées, horaires, cartes relevées), rien n'est inventé.
// Règle unique : une page n'existe qu'à partir de MIN_ENVIE cafés. En dessous elle est absente d'ici : 404, hors sitemap, aucun lien.
import { slot } from './hours';
import type { CafeMenu } from '../db/schema';
import { ENVIES, MIN_ENVIE, fold, quartierSlug, tagLabel } from '../domain/cafes';
import { haversineMeters, walkOrder } from './geo';

export interface ThemeCafe { id: string; slug: string; name: string; quartier: string | null; lat: number; lon: number; tags: string[]; specialties?: string[]; status: string }
export interface HourRow { cafeId: string; weekday: number; opens: string; closes: string; verifiedAt: Date }
/** Réponse en texte, suivie au besoin d'une liste de liens (chemins relatifs à la ville). */
export interface Faq { q: string; a: string; links?: { name: string; path: string }[] }
export interface DayHours { day: string; slots: string[] }
export interface ThemePage<T extends ThemeCafe = ThemeCafe> {
  kind: 'cafes' | 'quartier'; slug: string;
  /** Chemin relatif à la ville : `cafes/brunch/`, `quartier/centre-carre/`. */
  path: string;
  /** Tag d'origine d'un thème à tag : les attributs d'une fiche pointent vers lui. */
  tag?: string;
  label: string; title: string; h1: string;
  /** La question à laquelle la page répond et sa réponse en une phrase (FAQ de la page ville) ; intro = cette phrase, le fait du thème, la date. */
  q: string; lead: string; intro: string;
  /** note : le fait propre au thème (distance, prix relevé) ; hours : les horaires des jours du thème, sans créneau = fermé. */
  cafes: { cafe: T; note?: string; hours?: DayHours[] }[];
  /** Quartier : longueur du tour en mètres, à vol d'oiseau ; `cafes` est alors dans l'ordre de marche. */
  tour?: number;
  faq: Faq[];
}
export interface CityCtx { slug: string; name: string; /** Dates de vérification des fiches (au moins une). */ verified: Date[] }

const SATURDAY = 5, SUNDAY = 6; // opening_hours.weekday : 0 = lundi
export const meters = (m: number) => (m < 1000 ? `${Math.round(m / 10) * 10}\u00A0m` : `${(m / 1000).toFixed(1).replace('.', ',')}\u00A0km`);
export const eur = (n: number) => new Intl.NumberFormat('fr-BE', { style: 'currency', currency: 'EUR' }).format(n);
const monthYear = (d: Date) => d.toLocaleDateString('fr-BE', { month: 'long', year: 'numeric', timeZone: 'Europe/Brussels' });

/** « en décembre 2026 », ou « entre décembre 2026 et février 2027 » si les dates s'étalent : jamais un mois écrit en dur. */
export function verifiedLabel(dates: Date[]): string {
  const t = dates.map((d) => d.getTime());
  const [a, b] = [monthYear(new Date(Math.min(...t))), monthYear(new Date(Math.max(...t)))];
  return a === b ? `en ${a}` : `entre ${a} et ${b}`;
}

/** Couverture des horaires : des horaires partiels ne sont jamais présentés comme complets. Une fiche en pause n'en a pas. */
export function hoursCoverage(cafes: ThemeCafe[], hours: HourRow[]) {
  const open = new Set(cafes.filter((c) => c.status === 'published').map((c) => c.id));
  const rows = hours.filter((h) => open.has(h.cafeId));
  const known = new Set(rows.map((h) => h.cafeId));
  return { known, label: known.size ? `Horaires vérifiés pour ${known.size} des ${cafes.length} cafés du guide, ${verifiedLabel(rows.map((h) => h.verifiedAt))}.` : '' };
}

/** Boissons du tableau « Prix relevés » : le premier article de la carte qui porte exactement ce nom (« Espresso · Blend » compte, « Espresso double » non). */
export const DRINKS = ['Espresso', 'Cappuccino', 'Flat white', 'Matcha latte'] as const;
const DRINK_RE = [/^e[sx]presso$/, /^cappuccino$/, /^flat white$/, /^matcha latte$/];
export function menuPrices(menu: CafeMenu): (number | null)[] {
  const items = menu.sections.flatMap((s) => s.items).filter((it) => it.price != null);
  return DRINK_RE.map((re) => items.find((it) => re.test(fold(it.name.split(/ [·—] /)[0])))?.price ?? null);
}
export const frDate = (iso: string) => iso.split('-').reverse().join('/');

// Textes : {n} = nombre de cafés, {v} = ville. Toujours au pluriel (jamais de page sous 3 cafés).
const TAG_THEMES = [
  { slug: 'specialite', tag: 'specialty', title: 'Café de spécialité à {v} : {n} coffee shops', h1: 'Où boire un bon café de spécialité à {v}', q: 'Où boire un café de spécialité à {v} ?', lead: '{n} coffee shops du guide servent du café de spécialité à {v}.' },
  { slug: 'brunch', tag: 'brunch', title: 'Brunch à {v} : {n} cafés où bruncher', h1: 'Où bruncher à {v}', q: 'Où bruncher à {v} ?', lead: '{n} cafés du guide proposent un brunch à {v}.' },
  { slug: 'terrasse', tag: 'terrasse', title: 'Cafés avec terrasse à {v} : {n} adresses', h1: 'Les cafés avec terrasse à {v}', q: 'Quels cafés ont une terrasse à {v} ?', lead: '{n} cafés du guide ont une terrasse à {v}.' },
  { slug: 'matcha', tag: 'matcha', title: 'Matcha à {v} : {n} cafés qui en servent', h1: 'Où boire un matcha à {v}', q: 'Où boire un matcha à {v} ?', lead: '{n} cafés du guide servent du matcha à {v}.' },
  { slug: 'torrefacteurs', tag: 'torrefaction', title: 'Torréfacteurs à {v} : {n} cafés qui torréfient sur place', h1: 'Les torréfacteurs de {v}', q: 'Quels cafés torréfient sur place à {v} ?', lead: '{n} cafés du guide torréfient leurs grains sur place à {v}.' },
  { slug: 'chiens-admis', tag: 'chiens', title: 'Cafés où les chiens sont admis à {v}', h1: 'Les cafés où ton chien est le bienvenu à {v}', q: 'Dans quels cafés les chiens sont-ils admis à {v} ?', lead: '{n} cafés du guide annoncent accepter les chiens à {v}.' },
  // La page dit seulement ce que chaque lieu annonce : le Wi-Fi (tag teletravail) ou « un lieu où travailler » (spécialité WORK_PLACE, sans le tag). La note de chaque café précise lequel.
  { slug: 'travailler', tag: 'teletravail', title: 'Cafés où travailler à {v} : {n} adresses', h1: 'Où travailler dans un café à {v}', q: 'Dans quels cafés travailler à {v} ?', lead: '{n} cafés du guide annoncent le Wi-Fi ou se présentent comme un lieu où travailler à {v}.', extra: 'Sous chaque café, ce que le lieu annonce lui-même, rien de plus.' },
];
/** Spécialité posée par le seed quand un lieu se présente lui-même comme un endroit où travailler (source officielle citée dans data/). */
const WORK_PLACE = 'télétravail';
const worksHere = (c: ThemeCafe) => c.tags.includes('teletravail') || Boolean(c.specialties?.includes(WORK_PLACE));
const SUNDAY_THEME = { slug: 'ouvert-dimanche', label: 'Ouverts le dimanche', title: 'Cafés ouverts le dimanche à {v} : {n} adresses et leurs horaires', h1: 'Les cafés ouverts le dimanche à {v}', q: 'Quels cafés sont ouverts le dimanche à {v} ?', lead: '{n} cafés du guide ouvrent le dimanche à {v}.' };
/** La page « ouverts aujourd'hui » d'une ville (cafes/ouverts-aujourdhui.astro) : calculée à l'heure de la visite, donc hors du résolveur. */
export const OPEN_DAY = { path: 'cafes/ouverts-aujourdhui/', label: 'Ouverts aujourd’hui' };
/** Repères par ville : les cafés les plus proches, triés par distance. Coordonnées : OpenStreetMap (ODbL), nœud 5307127700 pour la gare. */
const LANDMARKS: Record<string, { slug: string; label: string; title: string; h1: string; q: string; lead: string; from: string; lat: number; lon: number }[]> = {
  liege: [{ slug: 'gare-guillemins', label: 'Près de la gare des Guillemins', title: 'Cafés près de la gare de Liège-Guillemins', h1: 'Un café près de la gare des Guillemins', q: 'Où prendre un café près de la gare de Liège-Guillemins ?', lead: 'Les {n} cafés du guide les plus proches de la gare de Liège-Guillemins, du plus près au plus loin.', from: 'de la gare des Guillemins', lat: 50.624728, lon: 5.567065 }],
};
const LANDMARK_SIZE = 5;
/** Titres soignés des quartiers connus ; tout autre quartier prend le gabarit générique dès qu'il atteint le seuil. */
const QUARTIER_COPY: Record<string, { title: string; h1: string }> = {
  'liege/centre-carre': { title: 'Cafés dans le Carré à Liège', h1: 'Les cafés du Carré' },
  'liege/centre': { title: 'Cafés dans le centre de Liège', h1: 'Les cafés du centre de Liège' },
  'liege/saint-jacques-avroy': { title: 'Cafés à Saint-Jacques et Avroy (Liège)', h1: 'Les cafés de Saint-Jacques et d’Avroy' },
  'liege/hors-chateau-marche': { title: 'Cafés de Hors-Château et du Marché (Liège)', h1: 'Les cafés de Hors-Château et du Marché' },
  'liege/saint-paul-cathedrale': { title: 'Cafés du quartier Saint-Paul et Cathédrale (Liège)', h1: 'Les cafés du quartier Saint-Paul' },
};

/** « Centre / Carré (5), Outremeuse (2). », du plus fourni au moins fourni. */
export function counts(values: (string | null)[]): string {
  const n = new Map<string, number>();
  for (const v of values) if (v) n.set(v, (n.get(v) ?? 0) + 1);
  return `${[...n].sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0], 'fr')).map(([k, c]) => `${k} (${c})`).join(', ')}.`;
}

/** Toutes les pages thématiques et quartier qui existent pour cette ville (seuil appliqué). `hours` et `menus` : ceux des cafés listés. */
export function cityPages<T extends ThemeCafe>(city: CityCtx, cafes: T[], hours: HourRow[] = [], menus: ReadonlyMap<string, CafeMenu> = new Map()): ThemePage<T>[] {
  const when = verifiedLabel(city.verified);
  const cov = hoursCoverage(cafes, hours);
  const slots = (id: string, weekday: number) => hours.filter((h) => h.cafeId === id && h.weekday === weekday).sort((a, b) => a.opens.localeCompare(b.opens));
  const day = (id: string, weekday: number): DayHours => ({ day: weekday === SUNDAY ? 'Dimanche' : 'Samedi', slots: slots(id, weekday).map((h) => slot(h)) });
  const sunday = cafes.filter((c) => cov.known.has(c.id) && slots(c.id, SUNDAY).length > 0);
  const notes: Record<string, (c: T) => string | undefined> = {
    matcha: (c) => {
      const menu = menus.get(c.id), price = menu && menuPrices(menu)[DRINKS.indexOf('Matcha latte')];
      return menu && price ? `Matcha latte : ${eur(price)} (prix relevé le ${frDate(menu.retrieved_at)})` : undefined;
    },
    travailler: (c) => {
      const said = [c.specialties?.includes(WORK_PLACE) && 'se présente comme un lieu où travailler', c.tags.includes('teletravail') && 'annonce le Wi-Fi'].filter(Boolean).join(' et ');
      return said.charAt(0).toUpperCase() + said.slice(1);
    },
  };
  const tagThemes = TAG_THEMES.map((t) => ({
    kind: 'cafes' as const, label: tagLabel(t.tag), extra: ENVIES.find((e) => e.tag === t.tag)?.blurb, ...t,
    cafes: cafes.filter((c) => (t.slug === 'travailler' ? worksHere(c) : c.tags.includes(t.tag))).map((cafe) => ({ cafe, note: notes[t.slug]?.(cafe), hours: t.slug === 'brunch' && cov.known.has(cafe.id) ? [day(cafe.id, SATURDAY), day(cafe.id, SUNDAY)] : undefined })),
  }));
  const landmarks = (LANDMARKS[city.slug] ?? []).map((l) => ({
    ...l, kind: 'cafes' as const, extra: 'Distances à vol d’oiseau, calculées depuis OpenStreetMap.',
    cafes: cafes.map((cafe) => ({ cafe, m: haversineMeters(l, cafe) })).sort((a, b) => a.m - b.m).slice(0, LANDMARK_SIZE)
      .map(({ cafe, m }) => ({ cafe, note: `${meters(m)} ${l.from}, à vol d’oiseau` })),
  }));
  const byQuartier = Map.groupBy(cafes.filter((c) => c.quartier), (c) => c.quartier!);
  const quartiers = [...byQuartier].sort((a, b) => b[1].length - a[1].length).map(([name, list]) => {
    const slug = quartierSlug(name), copy = QUARTIER_COPY[`${city.slug}/${slug}`];
    const spread = Math.max(...list.flatMap((a) => list.map((b) => haversineMeters(a, b))));
    const walk = walkOrder(list);
    return {
      kind: 'quartier' as const, tour: walk.reduce((s, x) => s + x.m, 0), slug, label: name, title: `${copy?.title ?? `Cafés du quartier ${name} à {v}`} : {n} adresses`, h1: copy?.h1 ?? `Les cafés du quartier ${name}`,
      q: `Quels cafés trouver dans le quartier ${name} à {v} ?`, lead: `{n} cafés du guide sont dans le quartier ${name}, à {v}.`,
      extra: `Ils sont à moins de ${meters(Math.ceil(spread / (spread < 1000 ? 10 : 100)) * (spread < 1000 ? 10 : 100))} les uns des autres, à vol d’oiseau.`, cafes: walk.map(({ point, m }, i) => ({ cafe: point, note: i ? `À ${meters(Math.max(m, 10))} de l’adresse ${i}` : 'Départ du tour' })),
    };
  });
  const link = (c: T) => ({ name: c.name, path: `${c.slug}/` });
  const drafts = [
    ...tagThemes,
    {
      ...SUNDAY_THEME, kind: 'cafes' as const, lead: `${SUNDAY_THEME.lead} ${cov.label}`, extra: 'Un café absent de cette liste n’est pas forcément fermé le dimanche.',
      cafes: sunday.map((cafe) => ({ cafe, hours: [day(cafe.id, SUNDAY)] })).sort((a, b) => slots(a.cafe.id, SUNDAY)[0].opens.localeCompare(slots(b.cafe.id, SUNDAY)[0].opens)),
    },
    ...landmarks,
    ...quartiers,
  ];
  return drafts.filter((d) => d.cafes.length >= MIN_ENVIE).map((d) => {
    const fill = (s: string) => s.replaceAll('{n}', String(d.cafes.length)).replaceAll('{v}', city.name);
    const list = d.cafes.map((x) => x.cafe);
    const known = list.filter((c) => cov.known.has(c.id));
    const faq: Faq[] = [
      d.kind === 'cafes'
        ? { q: `Dans quels quartiers de ${city.name} sont ces cafés ?`, a: counts(list.map((c) => c.quartier)) }
        : { q: 'Que proposent les cafés de ce quartier ?', a: counts(list.flatMap((c) => c.tags.map(tagLabel))) },
    ];
    if (d.slug !== SUNDAY_THEME.slug && known.length) {
      const open = known.filter((c) => sunday.includes(c));
      faq.push({
        q: 'Lesquels sont ouverts le dimanche ?',
        a: `Horaires connus pour ${known.length} des ${list.length} cafés de cette page. ${open.length ? 'Ouvert le dimanche :' : 'Aucun n’ouvre le dimanche.'}`,
        links: open.map(link),
      });
    }
    for (const l of landmarks.filter((l) => l.slug !== d.slug)) {
      const [near] = list.map((cafe) => ({ cafe, m: haversineMeters(l, cafe) })).sort((a, b) => a.m - b.m);
      faq.push({ q: `Lequel est le plus proche ${l.from} ?`, a: `À ${meters(near.m)} ${l.from}, à vol d’oiseau :`, links: [link(near.cafe)] });
    }
    return {
      kind: d.kind, slug: d.slug, path: `${d.kind}/${d.slug}/`, tag: 'tag' in d ? d.tag : undefined, label: d.label, title: fill(d.title), h1: fill(d.h1),
      q: fill(d.q), lead: fill(d.lead), intro: [fill(d.lead), d.extra, `Fiches vérifiées ${when}.`].filter(Boolean).join(' '), cafes: d.cafes, tour: 'tour' in d ? d.tour : undefined, faq,
    };
  });
}

/** FAQ de la page ville, générée depuis les mêmes données : compte, pages existantes, quartiers, prix relevés. */
export function cityFaq(city: CityCtx, cafes: ThemeCafe[], pages: ThemePage[], menus: ReadonlyMap<string, CafeMenu> = new Map()): Faq[] {
  const espresso = [...menus.values()].flatMap((m) => menuPrices(m)[0] ?? []);
  const [min, max] = [Math.min(...espresso), Math.max(...espresso)];
  return [
    { q: `Combien de coffee shops compte le guide à ${city.name} ?`, a: `${cafes.length} adresses, vérifiées ${verifiedLabel(city.verified)}.` },
    ...['torrefacteurs', 'brunch', SUNDAY_THEME.slug].flatMap((slug) => pages.filter((p) => p.kind === 'cafes' && p.slug === slug))
      .map((p) => ({ q: p.q, a: p.lead, links: [{ name: p.h1, path: p.path }, ...p.cafes.map((x) => ({ name: x.cafe.name, path: `${x.cafe.slug}/` }))] })),
    { q: `Dans quels quartiers de ${city.name} sont les cafés ?`, a: counts(cafes.map((c) => c.quartier)), links: pages.filter((p) => p.kind === 'quartier').map((p) => ({ name: p.h1, path: p.path })) },
    ...(espresso.length ? [{
      q: `Combien coûte un espresso à ${city.name} ?`,
      a: `${min === max ? eur(min) : `De ${eur(min)} à ${eur(max)}`}, sur ${espresso.length} carte${espresso.length > 1 ? 's relevées' : ' relevée'} ${verifiedLabel([...menus.values()].map((m) => new Date(m.retrieved_at)))}.`,
    }] : []),
  ];
}

/** FAQ visible → FAQPage (les liens y deviennent des noms, en texte). */
export const jsonLdFaq = (faq: Faq[]) => ({
  '@context': 'https://schema.org', '@type': 'FAQPage',
  mainEntity: faq.map((f) => ({ '@type': 'Question', name: f.q, acceptedAnswer: { '@type': 'Answer', text: [f.a, f.links?.map((l) => l.name).join(', ')].filter(Boolean).join(' ') } })),
});
