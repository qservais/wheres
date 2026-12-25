// Données du passeport, partagées par ses écrans (tableau de bord, planche, journal, portefeuille, document) et par Moi.
// Lecture seule : seul le tableau de bord (`award`) attribue ce qui est déjà mérité, pour pouvoir le révéler (`newly`). Aucune règle de déblocage ici.
import { and, eq } from 'drizzle-orm';
import type { Db } from '../db/client';
import { cities, collections, countries } from '../db/schema';
import { badgeKind, evaluateBadges, listUserBadges, loadGuide, type BadgeEvaluation, type BadgeInfo } from './badges';
import { listVisits } from './collection';
import { myStickers } from './shop';
import { ownedSticker } from '../lib/stickers';
import { reachHref, stickerName, withinReach } from '../lib/sticker-collection';

export type PassportVisit = Awaited<ReturnType<typeof listVisits>>[number];

/** Villes publiées qui ont une sélection de référence, avec leur pays. */
const publishedRefCities = (db: Db) => db.select({ id: cities.id, slug: cities.slug, name: cities.nameFr, countrySlug: countries.slug, country: countries.nameFr })
  .from(collections).innerJoin(cities, eq(cities.id, collections.cityId)).innerJoin(countries, eq(countries.id, cities.countryId))
  .where(and(eq(collections.kind, 'city_reference'), eq(cities.status, 'published'))).all();

/**
 * Bronze, Argent, Or : ils se comptent en cafés au passeport, on le dit. Tout le reste garde sa phrase, Local Legend compris
 * (cafés tamponnés sur place) et le carnet complet (quartiers), qui sont aussi de la famille « ville ». Ponctuation comprise.
 */
export const goalText = (id: string, i: BadgeInfo, left: number) => (['bronze', 'argent', 'or'].includes(badgeKind(id)) && i.city
  ? `Plus qu${left === 1 ? '’un café' : `e ${left} cafés`} à ${i.city} pour décrocher le sticker ${i.name}\u00a0!`
  : `${left === 1 ? 'Plus qu’un pas' : `Encore ${left}`} pour ${stickerName(i)}.`);

/** « Et maintenant ? » : l'objectif public le plus proche (withinReach) et le lien vers les cafés qui le font avancer. */
export async function nextGoal(db: Db, lang: string, ev: Pick<BadgeEvaluation, 'progress' | 'info' | 'awarded'>) {
  const rc = await publishedRefCities(db);
  const reach = withinReach(ev.progress, ev.info, new Set(ev.awarded), new Set(rc.map((c) => c.slug)));
  if (!reach) return null;
  const i = ev.info[reach.id], left = reach.p.target - reach.p.current;
  const { href, filtered } = reachHref(reach.id, i, lang, new Map(rc.map((c) => [c.slug, c.countrySlug])));
  return { text: goalText(reach.id, i, left), href, cta: filtered ? 'Voir les cafés qui comptent' : 'Explorer' };
}

export async function loadPassport(db: Db, userId: string, { award = false } = {}) {
  const guide = loadGuide(db);
  // L'évaluation peut attribuer un badge (`award`) : les badges détenus se lisent alors après elle. Tout le reste part en même temps.
  const evaluation = evaluateBadges(db, userId, new Date(), { award, guide });
  const [{ progress, info, newly }, held, history, refCities, shopBought, [refs]] = await Promise.all([
    evaluation, award ? evaluation.then(() => listUserBadges(db, userId)) : listUserBadges(db, userId), listVisits(db, userId), publishedRefCities(db), myStickers(db, userId), guide,
  ]);

  // Villes : villes publiées de la sélection + villes visitées hors sélection (souvenirs compris).
  type CityRow = { slug: string; name: string; countrySlug: string; country: string; cafes: Set<string>; dated: PassportVisit[]; unknown: boolean };
  const byCity = new Map<string, CityRow>();
  for (const c of refCities) byCity.set(c.slug, { ...c, cafes: new Set(), dated: [], unknown: false });
  for (const v of history) {
    const c = byCity.get(v.citySlug) ?? { slug: v.citySlug, name: v.cityName, countrySlug: v.countrySlug, country: v.countryName, cafes: new Set<string>(), dated: [], unknown: false };
    c.cafes.add(v.cafeId);
    if (v.retro === 'unknown') c.unknown = true; else c.dated.push(v);
    byCity.set(v.citySlug, c);
  }
  const refIds = new Map(refs.map((r) => [r.citySlug, new Set(r.cafeIds)]));
  // Ville complétée : même règle que addPastVisits (tous les cafés de la sélection au passeport, souvenirs compris).
  const carnet = [...byCity.values()].map((c) => {
    const ref = refIds.get(c.slug);
    const current = ref ? [...ref].filter((id) => c.cafes.has(id)).length : 0;
    // Premier passage : seulement si aucune visite de la ville n'a une date inconnue (elle pourrait être plus ancienne).
    const first = c.unknown ? undefined : c.dated.at(-1);
    return { ...c, first, discovered: c.cafes.size > 0, ref: ref?.size ? { current, target: ref.size } : undefined, complete: !!ref?.size && current === ref.size };
  }).sort((a, b) => Number(b.discovered) - Number(a.discovered) || a.name.localeCompare(b.name, 'fr'));
  // Ville active : la dernière explorée (visite datée la plus récente), sinon la première ville de la sélection. Jamais la position.
  const lastSlug = history.find((v) => v.retro !== 'unknown')?.citySlug ?? history[0]?.citySlug;
  const active = carnet.find((c) => c.slug === lastSlug) ?? carnet.find((c) => c.ref) ?? carnet[0];

  const heldIds = new Set(held.map((b) => b.badgeId));
  const mine = held.filter((b) => info[b.badgeId]).sort((a, b) => +new Date(b.awardedAt) - +new Date(a.awardedAt));
  const shopMine = shopBought.filter((b) => ownedSticker(b.stickerId)).reverse();
  return {
    progress, info, newly, history, held, heldIds, mine, shopMine, shopBought, carnet, active,
    publishedCities: new Set(refCities.map((c) => c.slug)),
    countryOf: new Map(carnet.map((c) => [c.slug, c.countrySlug])),
    cafeCount: new Set(history.map((v) => v.cafeId)).size,
    cityCount: carnet.filter((c) => c.discovered).length,
    ownedCount: mine.length + shopMine.length,
  };
}

export type Passport = Awaited<ReturnType<typeof loadPassport>>;

export const plural = (n: number, one: string, many: string) => `${n} ${n > 1 ? many : one}`;
export const cityHint = (r: { current: number; target: number }) =>
  r.current === r.target ? 'Tous les cafés de la sélection sont dans ton passeport.' : r.target - r.current === 1 ? 'Plus qu’un café à découvrir.' : `Encore ${r.target - r.current} cafés à découvrir.`;
