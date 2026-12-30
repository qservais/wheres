// Suggestions de la recherche (SearchBox) : calculées dans le navigateur sur un petit JSON des cafés listés, sans requête.
// Une adresse = un café : chaque adresse d'une enseigne est sa propre suggestion.
import { fold } from '../scripts/cafe-filter';

/** Café tel qu'embarqué dans la page : n = nom, a = adresse, d = quartier, h = lien de la fiche, v = sa ville quand ce n'est pas celle qu'on consulte. */
export type SuggestCafe = { n: string; a: string; d: string | null; h: string; v?: string };
export type SuggestCity = { n: string; h: string };
/** Filtre proposé : n = libellé, k = noms reconnus (pliés), c = nombre de cafés. */
export type SuggestEnvie = { n: string; k: string[]; c: number };
export type SuggestData = { cafes: SuggestCafe[]; cities: SuggestCity[]; envies?: SuggestEnvie[] };
/** kind café/ville : lien ; rue/quartier/filtre : texte de recherche à appliquer (un nom de filtre coche sa pastille, cafe-filter). */
export type Suggestion = { kind: 'cafe' | 'rue' | 'quartier' | 'ville' | 'filtre'; label: string; sub: string; href?: string; q?: string };

export const toSuggestData = (
  cafes: { name: string; address: string; quartier: string | null; slug: string; citySlug: string; countrySlug: string }[],
  cities: { nameFr: string; slug: string; countrySlug: string }[], lang: string, envies?: SuggestEnvie[],
  /** Ville consultée, s'il y en a plusieurs : ailleurs, un café se propose par sa fiche, jamais par sa rue ni son quartier. */
  ici?: string | null,
): SuggestData => ({
  envies,
  cafes: cafes.map((c) => ({ n: c.name, a: c.address, d: c.quartier, h: `/${lang}/${c.countrySlug}/${c.citySlug}/${c.slug}/`, ...(ici && c.citySlug !== ici ? { v: cities.find((x) => x.slug === c.citySlug)?.nameFr ?? c.citySlug } : {}) })),
  cities: cities.map((c) => ({ n: c.nameFr, h: `/${lang}/${c.countrySlug}/${c.slug}/` })),
});

/** « Rue de la Cathédrale 56 » → « Rue de la Cathédrale » ; une précision entre parenthèses part avec le numéro. */
export const streetOf = (address: string) => address.split(',')[0].replace(/\s*\([^)]*\)?\s*$/, '').replace(/\s+\d[\w/-]*$/, '').trim();

const plural = (n: number) => `${n} café${n > 1 ? 's' : ''}`;

/** Compte par clé, dans l'ordre de première apparition. */
function tally(keys: (string | null)[]) {
  const m = new Map<string, number>();
  for (const k of keys) if (k) m.set(k, (m.get(k) ?? 0) + 1);
  return [...m];
}

/** Champ vide : villes puis quartiers. Pendant la frappe : cafés, rues, quartiers, villes (sans accents, début de mot d'abord). */
export function suggest(data: SuggestData, raw: string, max = 8): Suggestion[] {
  const q = fold(raw);
  const locaux = data.cafes.filter((c) => !c.v); // rue et quartier filtrent la liste affichée : ceux d'une autre ville la videraient
  const quartiers = tally(locaux.map((c) => c.d)).sort((a, b) => a[0].localeCompare(b[0], 'fr'));
  const city = (c: SuggestCity): Suggestion => ({ kind: 'ville', label: c.n, sub: 'Ville', href: c.h });
  const quartier = ([d, n]: [string, number]): Suggestion => ({ kind: 'quartier', label: d, sub: `Quartier · ${plural(n)}`, q: d });
  if (!q) return [...data.cities.map(city), ...quartiers.map(quartier)].slice(0, max + 2);

  // Rang : 0 = le texte commence par la saisie, 1 = un mot commence par elle, 2 = contenu ailleurs, -1 = absent.
  const rank = (s: string) => { const f = fold(s); return f.startsWith(q) ? 0 : f.includes(` ${q}`) || f.includes(`-${q}`) ? 1 : f.includes(q) ? 2 : -1; };
  const ranked = <T,>(xs: T[], text: (x: T) => string) => xs.map((x) => [x, rank(text(x))] as const).filter(([, r]) => r >= 0).sort((a, b) => a[1] - b[1]).map(([x]) => x);

  const cafes = ranked(data.cafes, (c) => `${c.n} ${c.a} ${c.d ?? ''}`)
    .map((c): Suggestion => ({ kind: 'cafe', label: c.n, sub: [c.a, c.v ?? c.d].filter(Boolean).join(' · '), href: c.h }));
  const streets = ranked(tally(locaux.map((c) => streetOf(c.a))), ([s]) => s)
    .map(([s, n]): Suggestion => ({ kind: 'rue', label: s, sub: `Rue · ${plural(n)}`, q: s }));
  const qs = ranked(quartiers, ([d]) => d).map(quartier);
  const cs = ranked(data.cities, (c) => c.n).map(city);
  // Un filtre ne se propose que par un début de mot : « at » ne doit pas faire passer « Matcha » devant les cafés.
  const es = (data.envies ?? []).filter((e) => e.k.some((k) => k.startsWith(q) || k.includes(` ${q}`)))
    .map((e): Suggestion => ({ kind: 'filtre', label: e.n, sub: `Filtre · ${plural(e.c)}`, q: e.n }));
  // Filtres, villes et quartiers d'abord (peu nombreux, très parlants), puis les cafés, puis les rues.
  return [...es.slice(0, 2), ...cs, ...qs.slice(0, 3), ...cafes.slice(0, 5), ...streets.slice(0, 3)].slice(0, max);
}
