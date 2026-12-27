// Filtres de liste (Explorer, page ville, carte) : état lu dans l'URL, jamais de position dedans.
import type { IconName } from '../components/Icon.astro';
import { FILTER_TAGS, fold, tagLabel } from '../domain/cafes';

/** Picto de chaque attribut réel d'un café (tag sourcé). */
export const TAG_ICONS: Record<string, IconName> = {
  specialty: 'coffee', torrefaction: 'roaster', matcha: 'matcha', brunch: 'brunch', patisserie: 'pastry',
  terrasse: 'terrace', teletravail: 'wifi', filtre: 'filter-coffee', chiens: 'dog',
};

/** Libellé court d'un attribut (même donnée que tagLabel, formulé pour tenir dans une étiquette). */
export const attrLabel = (tag: string) => (tag === 'chiens' ? 'Chiens admis' : tagLabel(tag));

export type FilterState = { q: string; tags: string[]; unvisited: boolean };

export function readFilters(sp: URLSearchParams): FilterState {
  return {
    q: (sp.get('q') ?? '').slice(0, 80),
    tags: [...new Set(sp.getAll('tag'))].slice(0, 10),
    unvisited: sp.get('nonvisites') === '1',
  };
}

/**
 * Parcours sans JS : un bouton filtre envoie `toggle=tag:matcha` (ou `toggle=nonvisites`).
 * Renvoie l'URL relative de l'état basculé, ou null s'il n'y a rien à basculer.
 */
export function toggledUrl(url: URL): string | null {
  const t = url.searchParams.get('toggle');
  if (!t) return null;
  const sp = new URLSearchParams(url.searchParams);
  sp.delete('toggle');
  if (t === 'nonvisites') {
    if (sp.get('nonvisites') === '1') sp.delete('nonvisites'); else sp.set('nonvisites', '1');
  } else if (t.startsWith('tag:')) {
    const tag = t.slice(4);
    const tags = sp.getAll('tag');
    sp.delete('tag');
    for (const x of tags.includes(tag) ? tags.filter((x) => x !== tag) : [...tags, tag]) sp.append('tag', x);
  } else if (t === 'tout') {
    sp.delete('tag'); sp.delete('nonvisites'); sp.delete('q');
  }
  for (const [k, v] of [...sp]) if (!v) sp.delete(k, v);
  return `${url.pathname}${sp.size ? `?${sp}` : ''}`;
}

/** Noms sous lesquels on tape un filtre dans la recherche, sans accents ni casse : identifiant, libellé long, libellé court. */
const ALIASES: Record<string, string[]> = { teletravail: ['wifi', 'wi-fi'] };
export const envieNames = (tag: string) => [...new Set([tag, tagLabel(tag), attrLabel(tag), ...(ALIASES[tag] ?? [])].map(fold))];

/** Le filtre que la recherche nomme exactement (« Matcha », « café  filtre »), parmi ceux qui ont des cafés. « Matcha bar » reste du texte libre. */
export function envieOf(q: string, available: Set<string>): string | null {
  const f = fold(q).replace(/\s+/g, ' ');
  return (f && FILTER_TAGS.find((x) => available.has(x.tag) && envieNames(x.tag).includes(f))?.tag) || null;
}

/** Lien direct ou parcours sans JS : `?q=matcha` renvoie vers `?tag=matcha`, la même liste que la pastille, sans mot résiduel. */
export function envieUrl(url: URL, available: Set<string>): string | null {
  const tag = envieOf(url.searchParams.get('q') ?? '', available);
  if (!tag) return null;
  const sp = new URLSearchParams(url.searchParams);
  sp.delete('q');
  if (!sp.getAll('tag').includes(tag)) sp.append('tag', tag);
  return `${url.pathname}?${sp}`;
}

/**
 * Tri d'Explorer lu dans `?tri=`. Un membre qui a déjà des visites voit d'abord les cafés où il va le plus (`moi`, sans rien dans l'URL) ;
 * pour lui, l'ordre alphabétique se demande alors par `tri=nom`. `url` : la valeur à remettre dans l'URL pour garder ce tri.
 */
export function sortOf(t: string | null, hasVisits: boolean): { tri: '' | 'likes' | 'visites' | 'moi'; url: string } {
  if (t === 'likes' || t === 'visites') return { tri: t, url: t };
  return hasVisits && t !== 'nom' ? { tri: 'moi', url: '' } : { tri: '', url: hasVisits ? 'nom' : '' };
}

/** Filtres proposés par les suggestions du champ (lib/search-suggest) : libellé, noms reconnus, nombre de cafés. */
export const suggestEnvies = (cafes: { tags: string[] }[]) => FILTER_TAGS
  .map((f) => ({ n: attrLabel(f.tag), k: envieNames(f.tag), c: cafes.filter((x) => x.tags.includes(f.tag)).length }))
  .filter((e) => e.c > 0);
