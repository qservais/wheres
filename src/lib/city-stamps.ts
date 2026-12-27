// Timbres de ville « Coffee Post » (kit Timbres-Villes) : dessin seul, la progression et les dates restent hors de l'image.
// Le slug de la ville en base (jamais modifié) est relié au fichier du kit ; plusieurs graphies sont acceptées.

export interface CityStamp { file: string; width: number; height: number }

const L = { w: 420, h: 300 }; // paysage
const P = { w: 300, h: 400 }; // portrait
const KIT: Record<string, { w: number; h: number; slugs: string[] }> = {
  liege: { ...L, slugs: ['liege'] },
  brussels: { ...P, slugs: ['bruxelles', 'brussel', 'brussels'] },
  antwerp: { ...P, slugs: ['anvers', 'antwerpen', 'antwerp'] },
  ghent: { ...L, slugs: ['gand', 'gent', 'ghent'] },
  bruges: { ...L, slugs: ['bruges', 'brugge'] },
  namur: { ...L, slugs: ['namur', 'namen'] },
  leuven: { ...P, slugs: ['louvain', 'leuven'] },
  mons: { ...P, slugs: ['mons', 'bergen'] },
  maastricht: { ...L, slugs: ['maastricht'] },
  aachen: { ...P, slugs: ['aix-la-chapelle', 'aachen', 'aken'] },
  lille: { ...L, slugs: ['lille', 'rijsel'] },
  paris: { ...P, slugs: ['paris', 'parijs'] },
};

const BY_SLUG = new Map(Object.entries(KIT).flatMap(([id, k]) => k.slugs.map((s) => [s, { file: `/brand/city-stamps/${id}.svg`, width: k.w, height: k.h }] as const)));

/** Le timbre en PNG pour l'app, qui ne lit pas le SVG (scripts/brand-png.mjs) ; null si la ville n'a pas de dessin. */
export const stampPng = (slug: string) => BY_SLUG.get(slug)?.file.replace('/city-stamps/', '/city-stamps/png/').replace('.svg', '.png') ?? null;

/** Visa générique pour une ville sans timbre dessiné. */
export const GENERIC_VISA: CityStamp = { file: '/brand/stamps/visa-city-generic.svg', width: 96, height: 96 };
/** Timbre de la ville, ou le visa générique si le kit n'en a pas. */
export const stampFor = (slug: string): CityStamp => BY_SLUG.get(slug) ?? GENERIC_VISA;
