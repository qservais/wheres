// Prototype privé (issue 152) : « Mon Liège en 3 cafés ». Trois adresses choisies, un motif par adresse, un dessin de la ville.
// Le lien ne porte que des identifiants de fiches publiques, un motif pris dans une liste et un dessin : ni nom, ni date, ni visite, ni texte libre.
import { TEMP_CLOSED, statusAt, type OpenStatus, type Times } from './open-status';

export const SLOTS = ['a', 'b', 'c'] as const;
export type Slot = (typeof SLOTS)[number];

/** Raisons courtes, choisies dans une liste : rien de privé ne peut s'y glisser, et la carte garde sa mesure. */
export const MOTIFS = {
  filtre: 'Pour le café filtre',
  calme: 'Pour travailler au calme',
  brunch: 'Pour le brunch',
  douceurs: 'Pour les pâtisseries',
  terrasse: 'Pour la terrasse',
  papoter: 'Pour papoter',
  emporter: 'Pour un café à emporter',
  ambiance: 'Pour l’ambiance',
} as const;
export type Motif = keyof typeof MOTIFS;

/** Dessins originaux du kit, identifiants et fichiers inchangés. */
export const DESSINS = {
  liege: { label: 'Liège, la Montagne de Bueren et le Perron', file: '/brand/city-stamps/liege.svg' },
  outremeuse: { label: 'Outremeuse', file: '/brand/stickers/07-outremeuse.svg' },
  'hors-chateau': { label: 'Hors-Château', file: '/brand/stickers/08-hors-chateau.svg' },
  'centre-liege': { label: 'Le Carré', file: '/brand/stickers/09-centre-liege.svg' },
} as const;
export type Dessin = keyof typeof DESSINS;

export interface Selection { picks: { slug: string; motif: Motif }[]; dessin: Dessin }
export type Problem = 'incomplet' | 'doublon' | 'inconnu';

const has = <T extends object>(o: T, k: string | null): k is Extract<keyof T, string> => !!k && Object.hasOwn(o, k);

/** Exactement trois adresses connues et distinctes, chacune avec son motif, et un dessin. Rien d'invalide ne passe. */
export function readSelection(sp: URLSearchParams, known: (slug: string) => boolean): { selection: Selection } | { problem: Problem } {
  const slugs = SLOTS.map((s) => sp.get(s) ?? ''), motifs = SLOTS.map((s) => sp.get(`m${s}`)), dessin = sp.get('dessin');
  if (slugs.some((s) => !s) || motifs.some((m) => !m) || !dessin) return { problem: 'incomplet' };
  if (new Set(slugs).size < SLOTS.length) return { problem: 'doublon' };
  if (!slugs.every(known) || !motifs.every((m) => has(MOTIFS, m)) || !has(DESSINS, dessin)) return { problem: 'inconnu' };
  return { selection: { picks: slugs.map((slug, i) => ({ slug, motif: motifs[i] as Motif })), dessin } };
}

export function writeSelection(s: Selection) {
  const sp = new URLSearchParams();
  s.picks.forEach((p, i) => { sp.set(SLOTS[i], p.slug); sp.set(`m${SLOTS[i]}`, p.motif); });
  sp.set('dessin', s.dessin);
  return sp;
}

export interface GuestCafe { slug: string; status: string; times: Times | null }
/** `open` : l'horaire du moment, calculé à l'ouverture du lien. `gone` : l'adresse a fermé pour de bon, ou n'est plus au guide. */
export type GuestLine = { slug: string; motif: Motif } & ({ gone: 'closed' | 'missing' } | { gone?: undefined; open: OpenStatus });

/** Ce que voit le destinataire, à l'instant où il ouvre : le lien ne garde aucun horaire, tout se relit dans le guide. Un lien révoqué ne rend rien. */
export function guestLines(s: Selection, find: (slug: string) => GuestCafe | undefined, now: Date, revoked = false): GuestLine[] | null {
  if (revoked) return null;
  return s.picks.map(({ slug, motif }) => {
    const c = find(slug);
    if (!c || c.status === 'closed') return { slug, motif, gone: c ? 'closed' : 'missing' };
    return { slug, motif, open: c.status === 'published' && c.times ? statusAt(c.times, now) : TEMP_CLOSED };
  });
}
