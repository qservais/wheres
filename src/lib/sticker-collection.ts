// Affichage de la collection (passeport, planche, profil public) : noms et « prochain sticker ».
// Lecture seule des données déjà calculées par src/domain/badges.ts ; aucune règle de déblocage ici.
import { BADGE_RULES, type BadgeInfo, type Progress } from '../domain/badges';
import { quartierSlug } from '../domain/cafes';
import type { Passport } from '../domain/passport';
import { badgeArtSrc, ownedSticker, stickerPng, stickerSrc } from './stickers';

/** Titre et petite ligne passés à BadgeStamp (nom de ville pour un palier, ville pour un quartier ou un thème). */
export const stampText = (i: BadgeInfo) => {
  const ville = i.family === 'ville';
  return { title: ville ? (i.city ?? i.name) : i.name, sub: ville ? i.name : i.family === 'voyage' ? '' : (i.city ?? '') };
};

/** Nom lisible hors contexte : « Liège · Bronze », « Outremeuse », « First Sip ». */
export const stickerName = (i: BadgeInfo) => (i.family === 'ville' && i.city ? `${i.city} · ${i.name}` : i.name);

/** Le sticker non obtenu le plus avancé (part faite, puis moins de cafés restants, puis nom). */
export function nextSticker(progress: Record<string, Progress>, info: Record<string, BadgeInfo>, held: Set<string>) {
  let best: { id: string; p: Progress } | undefined;
  const score = (p: Progress) => p.current / p.target;
  for (const id of Object.keys(info)) {
    const p = progress[id];
    if (held.has(id) || !p || p.target <= 0 || ['boutique', 'eclaireurs'].includes(info[id].family)) continue;
    if (
      !best ||
      score(p) > score(best.p) ||
      (score(p) === score(best.p) && (p.target - p.current < best.p.target - best.p.current ||
        (p.target - p.current === best.p.target - best.p.current && info[id].name.localeCompare(info[best.id].name, 'fr') < 0)))
    ) best = { id, p };
  }
  return best;
}

/** Ordre éditorial des familles pour « À portée de main » : la ville d'abord, puis le local, puis le reste. */
export const REACH_FAMILY_ORDER: readonly BadgeInfo['family'][] = ['ville', 'quartier', 'theme', 'voyage', 'habitudes', 'avis', 'bienvenue'];

/**
 * « À portée de main » : l'objectif public le plus proche, choix déterministe.
 * Candidats : présents dans `info` (règles actives de BADGE_RULES ; les secrets n'y sont jamais), non obtenus, hors boutique,
 * progression mesurée 0 < current < target, ville publiée s'il y en a une, atteignable dans le guide d'aujourd'hui (`out`). Dans chaque famille : le moins de pas restants
 * (unités de la famille : cafés, villes, quartiers ou avis), puis l'id. Entre familles : REACH_FAMILY_ORDER, sans comparer les unités.
 */
export function withinReach(progress: Record<string, Progress>, info: Record<string, BadgeInfo>, held: Set<string>, publishedCities: Set<string>) {
  const best = new Map<BadgeInfo['family'], { id: string; p: Progress }>();
  for (const id of Object.keys(info).sort()) {
    const i = info[id], p = progress[id];
    if (held.has(id) || !p || p.target <= 0 || p.current <= 0 || p.current >= p.target || i.family === 'boutique' || i.out) continue;
    if (i.citySlug && !publishedCities.has(i.citySlug)) continue;
    const cur = best.get(i.family);
    if (!cur || p.target - p.current < cur.p.target - cur.p.current) best.set(i.family, { id, p });
  }
  for (const f of REACH_FAMILY_ORDER) if (best.has(f)) return best.get(f)!;
  return undefined;
}

/** Objectifs publics encore à gagner, atteignables dans le guide d'aujourd'hui, du plus avancé au moins avancé (« À gagner » de la planche). */
export function visibleGoals({ info, progress, heldIds, publishedCities }: Pick<Passport, 'info' | 'progress' | 'heldIds' | 'publishedCities'>) {
  const live = (i: BadgeInfo) => i.family !== 'boutique' && !i.out && (!i.citySlug || publishedCities.has(i.citySlug));
  return Object.keys(info).filter((id) => !heldIds.has(id) && live(info[id]) && (progress[id]?.target ?? 0) > 0)
    .sort((a, b) => progress[b].current / progress[b].target - progress[a].current / progress[a].target || a.localeCompare(b));
}

/** Un sticker est mérité mais pas encore attribué : le passeport web (à son ouverture), le prochain tampon ou `POST /api/me/stickers/` le donne, jamais une lecture de l'API. */
export const hasPending = ({ progress, heldIds }: Pick<Passport, 'progress' | 'heldIds'>) =>
  Object.entries(progress).some(([id, p]) => p.target > 0 && p.current >= p.target && !heldIds.has(id));

/** Lien vers les cafés qui font réellement avancer l'objectif (filtres existants d'Explorer / de la ville), sinon Explorer. */
export function reachHref(id: string, i: BadgeInfo, lang: string, countryOf: Map<string, string>): { href: string; filtered: boolean } {
  const [kind, , tag] = id.split(':');
  const city = i.citySlug && countryOf.get(i.citySlug) ? `/${lang}/${countryOf.get(i.citySlug)}/${i.citySlug}/` : undefined;
  const q = (p: Record<string, string>) => `?${new URLSearchParams({ ...p, nonvisites: '1' })}`;
  if (city && kind === 'quartier') return { href: `${city}${q({ q: i.name })}#toutes`, filtered: true };
  if (city && kind === 'theme') return { href: `${city}${q({ tag })}#toutes`, filtered: true };
  if (city && i.family !== 'avis') return { href: `${city}${q({})}#toutes`, filtered: true };
  if (kind === 'specialite') return { href: `/${lang}/explore/${q({ tag: 'specialty' })}`, filtered: true };
  return { href: `/${lang}/explore/`, filtered: false };
}

/**
 * Objectifs publics qu'un café non visité ferait avancer, d'après les mêmes règles que evaluateBadges (src/domain/badges.ts) :
 * quartier et thème seulement pour un café de la sélection de référence ; Tour de Liège / Hors des sentiers selon le quartier ;
 * Café de spécialité selon le tag. Les paliers de ville (tout café de la sélection) ne sont pas annotés : trop génériques.
 */
export function cafeObjectiveIds(c: { citySlug: string; quartier: string | null; tags: string[]; inReference: boolean }): string[] {
  const ids: string[] = [];
  const { slug: liege, centre } = BADGE_RULES.liege;
  if (c.inReference && c.quartier) ids.push(`quartier:${c.citySlug}:${quartierSlug(c.quartier)}`);
  if (c.inReference) for (const t of c.tags) if (BADGE_RULES.themes[t]) ids.push(`theme:${c.citySlug}:${t}`);
  if (c.citySlug === liege && c.quartier) { ids.push('tour-liege'); if (!centre.includes(c.quartier)) ids.push('hors-sentiers'); }
  if (c.tags.includes(BADGE_RULES.specialtyTag)) ids.push('specialite');
  return ids;
}

/** Parmi ces objectifs : le non obtenu le plus proche (pas restants, puis id), progression 0 comprise. */
export function closestOf(ids: string[], progress: Record<string, Progress>, info: Record<string, BadgeInfo>, held: Set<string>) {
  return ids.filter((id) => info[id] && progress[id] && !held.has(id) && progress[id].current < progress[id].target)
    .sort((a, b) => progress[a].target - progress[a].current - (progress[b].target - progress[b].current) || a.localeCompare(b))[0];
}

/**
 * Notifications de proximité (Shared/Cafes.swift, Hint) : par café, déjà visité ou sticker presque complété qu'il ferait avancer.
 * Quartiers et thèmes seulement (leur unité est le café), entamés, à trois cafés de la fin au plus. Les stickers secrets n'y sont jamais.
 */
export function nearbyHints(
  cafes: { id: string; citySlug: string; quartier: string | null; tags: string[] }[],
  pp: Pick<Passport, 'progress' | 'info' | 'heldIds'> & { history: { cafeId: string }[] }, reference: Set<string>,
) {
  const seen = new Set(pp.history.map((v) => v.cafeId));
  return Object.fromEntries(cafes.map((c) => {
    if (seen.has(c.id)) return [c.id, { seen: true }];
    const ids = cafeObjectiveIds({ ...c, inReference: reference.has(c.id) }).filter((id) => /^(quartier|theme):/.test(id) && pp.progress[id]?.current > 0);
    const id = closestOf(ids, pp.progress, pp.info, pp.heldIds);
    const left = id ? pp.progress[id].target - pp.progress[id].current : 0;
    return [c.id, id && left <= 3 ? { goal: stickerName(pp.info[id]), left } : {}];
  }));
}

/**
 * La collection telle que l'iPhone la garde (Shared/StickerBook.swift) : du plus récent au plus ancien, avec les images PNG.
 * Les stickers secrets comptent dans le total sans être nommés ; un badge au dessin de repli (autre ville) n'a pas d'image, il compte aussi.
 */
export function pocketCollection(pp: Pick<Passport, 'progress' | 'info' | 'heldIds' | 'publishedCities' | 'mine' | 'shopMine'>, secrets: number) {
  const reach = withinReach(pp.progress, pp.info, pp.heldIds, pp.publishedCities);
  const stickers = [
    ...pp.mine.map((b) => ({ at: +new Date(b.awardedAt), name: stickerName(pp.info[b.badgeId]), src: badgeArtSrc(b.badgeId) })),
    ...pp.shopMine.map((b) => { const art = ownedSticker(b.stickerId)!.art; return { at: +new Date(b.createdAt ?? 0), name: art.name, src: stickerSrc(art) }; }),
  ].filter((x) => x.src).sort((a, b) => b.at - a.at).map((x) => ({ name: x.name, art: stickerPng(x.src!) }));
  return {
    total: pp.mine.length + pp.shopMine.length + secrets,
    // `cafe` : il manque des cafés, pas des villes, des quartiers ou des avis. Le widget n'écrit « Plus qu'un café ! » qu'à cette condition.
    next: reach && { name: stickerName(pp.info[reach.id]), left: reach.p.target - reach.p.current, cafe: /^(bronze|argent|or|local-legend|quartier|theme):/.test(reach.id) },
    // Un même dessin peut servir à deux badges : une seule fois dans iMessage.
    stickers: stickers.filter((x, i) => stickers.findIndex((y) => y.art === x.art) === i),
  };
}
