// Filtres de liste (Explorer, page ville, carte) : état lu dans l'URL, jamais de position dedans.
import type { IconName } from '../components/Icon.astro';
import { tagLabel } from '../domain/cafes';

/** Picto de chaque attribut réel d'un café (tag sourcé). */
export const TAG_ICONS: Record<string, IconName> = {
  specialty: 'coffee', torrefaction: 'roaster', matcha: 'matcha', brunch: 'brunch', patisserie: 'pastry',
  terrasse: 'terrace', teletravail: 'laptop', filtre: 'filter-coffee', chiens: 'dog',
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
