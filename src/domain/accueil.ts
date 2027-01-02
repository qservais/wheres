// L'Accueil d'une ville : les mêmes choix pour le site mobile, le bureau et l'app (docs/api-mobile.md). Les pages et les routes ne font que mettre en forme.
// `accueilPublic` ne connaît personne et peut aller dans un cache partagé ; `accueilMembre` ne le peut jamais.
import { and, asc, count, desc, eq, inArray } from 'drizzle-orm';
import type { SessionUser } from '../auth/auth';
import type { Db } from '../db/client';
import { cafes as cafesTable, cities, countries, visits } from '../db/schema';
import { groupsOf } from './cafe-groups';
import { LISTED_STATUS, listPublishedCafes, openings, quartierSlug, type CafeSummary } from './cafes';
import { cityProgress, cityReferenceCafeIds, listFavorites, listVisits } from './collection';
import { badgeKind, evaluateBadges, FIRST_STAMP_WOFFEES, listUserBadges, type BadgeInfo, type Progress } from './badges';
import { aLAffiche } from './selections';
import { myRedemptions } from './shop';
import { habitudes, intentions, PAUSE, type Intentions, type Kind } from '../lib/habitudes';
import { heureLocale } from '../lib/heure-ville';
import { stampFor } from '../lib/city-stamps';
import { bonState, offerText } from '../lib/offers';
import { local, weekday, type Times } from '../lib/open-status';
import type { Pres } from '../lib/pres';
import { VILLE_COOKIE, VILLE_PARAM, villeConsultee } from '../lib/ville';
import { cafeObjectiveIds, stickerName } from '../lib/sticker-collection';
import { badgeArtSrc } from '../lib/stickers';
import { editee, libre, selectionDuMoment, type SelCafe, type Selection } from '../lib/selections';
import { cityPages, type HourRow, type ThemePage } from '../lib/themes';
import { angle, choisirUne, magazine, numero, semaine, type Une } from '../lib/une';

export interface Ville { id: string; slug: string; name: string; countrySlug: string; countryName: string; lat: number; lon: number; timezone: string; cafes: number }
/** Plans illustrés dessinés à ce jour. Une ville sans plan prend son timbre. */
const PLANS: Record<string, string> = { liege: '/brand/maps/liege-landscape.svg' };
export const planDe = (slug: string) => PLANS[slug] ?? null;
export const timbreDe = (slug: string) => stampFor(slug);

/** Les villes que l'on peut choisir : publiées, avec au moins un café listé. Par pays, puis par nom. */
export async function villes(db: Db): Promise<Ville[]> {
  return db.select({ id: cities.id, slug: cities.slug, name: cities.nameFr, countrySlug: countries.slug, countryName: countries.nameFr, lat: cities.lat, lon: cities.lon, timezone: cities.timezone, cafes: count(cafesTable.id) })
    .from(cities).innerJoin(countries, eq(countries.id, cities.countryId)).innerJoin(cafesTable, eq(cafesTable.cityId, cities.id))
    .where(and(eq(cities.status, 'published'), eq(countries.status, 'published'), inArray(cafesTable.status, [...LISTED_STATUS])))
    .groupBy(cities.id).orderBy(asc(countries.nameFr), asc(cities.nameFr));
}

/** La ville où un membre a noté sa dernière visite : celle qu'on lui ouvre tant qu'il n'en a choisi aucune. */
export async function villeDuMembre(db: Db, userId: string) {
  const r = await db.select({ slug: cities.slug }).from(visits).innerJoin(cafesTable, eq(cafesTable.id, visits.cafeId)).innerJoin(cities, eq(cities.id, cafesTable.cityId))
    .where(eq(visits.userId, userId)).orderBy(desc(visits.visitedOn), desc(visits.createdAt)).limit(1).get();
  return r?.slug ?? null;
}

/** La ville d'une page du guide (Accueil, Explorer, Carte) : `?ville=`, sinon le dernier choix ou la dernière visite d'un membre, sinon la plus fournie.
 *  Pour un invité, rien d'autre que l'adresse : sa page est la même pour tous (VilleInvite reprend son choix dans le navigateur). */
export async function lireVille(db: Db, { url, cookies, locals }: { url: URL; cookies: { get(name: string): { value: string } | undefined }; locals: { user?: { id: string } | null } }) {
  const liste = await villes(db), asked = url.searchParams.get(VILLE_PARAM), saved = locals.user ? cookies.get(VILLE_COOKIE)?.value : null;
  const choix = villeConsultee(liste, { asked, saved, fallback: locals.user && !asked && !saved && liste.length > 1 ? await villeDuMembre(db, locals.user.id) : null });
  return choix && { ...choix, liste, asked, param: choix.plusieurs ? choix.ville.slug : null };
}

export type AccueilCafe = CafeSummary & SelCafe & { photo: CafeSummary['photo']; times: Times | null };
/** Tout ce qu'une édition lit, une fois. */
export async function lireEdition(db: Db, ville: Ville, now: Date) {
  const [list, open, groups, affiche] = await Promise.all([listPublishedCafes(db, { citySlug: ville.slug }), openings(db, now), groupsOf(db), aLAffiche(db, ville.id, now)]);
  const cafes: AccueilCafe[] = list.filter((c) => c.countrySlug === ville.countrySlug).map((c) => ({ ...c, times: open.times(c), brand: groups.get(c.id)?.id ?? null }));
  // Les pages de thème et de quartier qui existent, au même seuil qu'en ligne. Seuls leur adresse et leurs cafés servent ici, pas leurs dates.
  const hours: HourRow[] = cafes.flatMap((c) => (c.times?.h ?? []).map(([weekday, opens, closes]) => ({ cafeId: c.id, weekday, opens, closes, verifiedAt: now })));
  const pages = cityPages({ slug: ville.slug, name: ville.name, verified: [now] }, cafes, hours);
  const { day } = local(now, ville.timezone); // la une, le numéro et la sélection de la semaine tournent à minuit dans la ville
  return { ville, now, day, numero: numero(day), cafes, pages, themes: new Map(pages.filter((p) => p.kind === 'cafes').map((p) => [p.slug, p.cafes.map((x) => x.cafe.id)])), ...affiche };
}
export type Edition = Awaited<ReturnType<typeof lireEdition>>;

export interface Quartier { name: string; slug: string; path: string; n: number; metres: number; sticker: string | null; cafe: AccueilCafe }
/** Un quartier par semaine, avec sa page et une adresse photographiée qui n'est pas déjà plus haut. */
function quartier(e: Edition, avoid: ReadonlySet<string>): Quartier | null {
  const list = e.pages.filter((p): p is ThemePage<AccueilCafe> => p.kind === 'quartier'), turn = semaine(e.day);
  for (let i = 0; i < list.length; i++) {
    const p = list[(turn + i) % list.length], cafe = p.cafes.map((x) => x.cafe).find((c) => c.photo && c.status === 'published' && !avoid.has(c.id));
    if (cafe) return { name: p.label, slug: p.slug, path: p.path, n: p.cafes.length, metres: Math.round(p.tour ?? 0), sticker: badgeArtSrc(`quartier:${e.ville.slug}:${p.slug}`) ?? null, cafe };
  }
  return null;
}

/** La suite de la page, sous la une et son rappel. `haut` : les adresses déjà montrées ; chacune n'apparaît qu'une fois. */
export function suite(e: Edition, haut: Iterable<string>) {
  const seen = new Set(haut), selection: Selection<AccueilCafe> | null = selectionDuMoment(e.edition, e.cafes, e.day, e.themes, seen);
  for (const c of selection?.apercu ?? []) seen.add(c.id);
  return { selection, quartier: quartier(e, seen) };
}

export interface Couverture { cafe: AccueilCafe; angle: string }
/** Les adresses du magazine. La une cède sa place à une sélection de la rédaction qui n'aurait plus deux adresses à elle. */
function couvertures(e: Edition, veut: (c: AccueilCafe) => boolean = () => true): Couverture[] {
  const list = magazine(e.cafes, e.day), garde = e.edition && editee(e.edition, e.cafes, e.day) ? e.edition : null;
  const cede = (c: AccueilCafe) => !garde || libre(garde, e.cafes, e.day, new Set([c.id]));
  const first = list.find((c) => veut(c) && cede(c)) ?? list.find(veut) ?? list[0];
  return first ? [first, ...list.filter((c) => c !== first)].map((cafe) => ({ cafe, angle: angle(cafe) })) : [];
}
export function accueilPublic(e: Edition) {
  const une = couvertures(e).slice(0, 5);
  return { numero: e.numero, une, ...suite(e, une.slice(0, 1).map((x) => x.cafe.id)) };
}

// ── Membre ───────────────────────────────────────────────────────────────────

/** Les réglages de l'appareil (src/lib/comme-dhab.ts). `dhab` : coupée, masquée aujourd'hui ou en silence, la suggestion ne se calcule pas. */
export interface Reglages { dhab: boolean; /** Masquée aujourd'hui, donc à un geste de revenir. */ masquee?: boolean; since?: string; pres: boolean }

const JOURS = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
const partie = (min: number) => (min < 11 * 60 + 30 ? 'matin' : min < 14 * 60 ? 'midi' : min < 18 * 60 ? 'après-midi' : 'soir');
/** « Mercredi matin », à l'heure de la ville : en tête de l'Accueil, sur ordinateur. */
export const moment = (now: Date, tz: string) => { const { day, min } = local(now, tz), j = JOURS[weekday(day)]; return `${j[0].toUpperCase()}${j.slice(1)} ${partie(min)}`; };
/** « Ton café du mercredi matin. » : seulement ce que les passages établissent, le jour, le moment, ou les deux. */
export function habituel(kind: Kind, now: Date, tz: string) {
  const { day, min } = local(now, tz), m = partie(min), j = JOURS[weekday(day)];
  if (kind === 'jour') return `Ton café du ${j}.`;
  return kind === 'creneau' ? `Ton café ${m === 'après-midi' ? 'de l’après-midi' : `du ${m}`}.` : `Ton café du ${j} ${m}.`;
}

export type Rappel =
  | { kind: 'bon'; id: string; title: string; cafe: string; endsAt: Date }
  | { kind: 'objectif'; id: string; info: BadgeInfo; name: string; reste: number; p: Progress; sticker: string | null; cafe: AccueilCafe | null }
  | { kind: 'premier'; woffees: number };
export const BON_JOURS = 7; // un bon se rappelle la semaine où il finit

/** L'objectif de cette ville le plus proche de la fin : un quartier d'abord, à égalité. Jamais un sticker secret (absent de `info`), ni un objectif hors d'atteinte. */
function objectif(slug: string, ev: { progress: Record<string, Progress>; info: Record<string, BadgeInfo>; awarded: string[] }) {
  const held = new Set(ev.awarded), rang = (i: BadgeInfo) => ['quartier', 'ville', 'theme'].indexOf(i.family);
  return Object.entries(ev.info).filter(([id, i]) => i.citySlug === slug && rang(i) >= 0 && !i.out && !held.has(id) && ev.progress[id] && ev.progress[id].current > 0 && ev.progress[id].current < ev.progress[id].target)
    .map(([id, i]) => ({ id, i, p: ev.progress[id], reste: ev.progress[id].target - ev.progress[id].current }))
    .sort((a, b) => a.reste - b.reste || rang(a.i) - rang(b.i) || a.id.localeCompare(b.id))[0];
}

export async function accueilMembre(db: Db, me: SessionUser, e: Edition, r: Reglages, escale = false) {
  const { ville, now, cafes } = e, by = new Map(cafes.map((c) => [c.id, c]));
  const [journal, favs, bons, ev, progres] = await Promise.all([
    listVisits(db, me.id), listFavorites(db, me.id), myRedemptions(db, me.id), evaluateBadges(db, me.id, now, { award: false }), cityProgress(db, me.id, ville.slug),
  ]);
  const ici = journal.filter((v) => v.citySlug === ville.slug), seen = new Set(ici.map((v) => v.cafeId));

  // Un seul journal pour les habitudes, mais la liste d'une seule ville : une habitude de Liège ne sort pas à Namur.
  const guide = cafes.map((c) => ({ id: c.id, quartier: c.quartier, status: c.status, times: c.times, tags: c.tags })), prefs = { since: r.since || undefined };
  const possibles: Intentions | null = r.dhab || r.masquee ? intentions(journal, guide, now, prefs) : null, envies = r.dhab ? possibles : null;
  const kind = envies && habitudes(journal, guide, now, prefs).find((h) => h.cafeId === envies.dhab.cafeId)?.kind;

  const dernier = ici.filter((v) => v.confirmation === 'confirmed' && v.confirmedAt && v.confirmedAt <= now).sort((a, b) => +b.confirmedAt! - +a.confirmedAt!)[0];
  const une: Une = choisirUne({ escale, tampon: dernier?.confirmedAt ?? null, dhab: !!envies, now });

  const tampon = une === 'carnet' ? await (async () => {
    // Ce qui a réellement changé : une adresse de plus seulement si c'est le premier passage.
    const held = await listUserBadges(db, me.id), gagnes = held.filter((b) => +new Date(b.awardedAt) >= +dernier.confirmedAt! && ev.info[b.badgeId]);
    return {
      visite: dernier.id, cafe: by.get(dernier.cafeId) ?? null, name: dernier.cafeName, slug: dernier.cafeSlug, heure: heureLocale(dernier.confirmedAt!, ville.timezone).slice(11), quartier: by.get(dernier.cafeId)?.quartier ?? null,
      premier: !ici.some((v) => v.cafeId === dernier.cafeId && v.id !== dernier.id), passages: ici.filter((v) => v.cafeId === dernier.cafeId).length, progres,
      jusqua: new Date(+dernier.confirmedAt! + PAUSE * 60_000),
      stickers: gagnes.map((b) => ({ name: stickerName(ev.info[b.badgeId]), src: badgeArtSrc(b.badgeId) ?? null })),
    };
  })() : null;

  // Tant que « Dans ton carnet » est là, rien ne réclame déjà la visite suivante : seul un bon qui finit se rappelle.
  const rappel = await (async (): Promise<Rappel | null> => {
    const bon = bons.filter((b) => b.citySlug === ville.slug && b.endsAt && bonState(b, now) === 'active' && +b.endsAt - +now < BON_JOURS * 864e5).sort((a, b) => +a.endsAt! - +b.endsAt!)[0];
    if (bon) return { kind: 'bon', id: bon.id, title: offerText(bon.title), cafe: bon.cafeName, endsAt: bon.endsAt! };
    if (une === 'carnet') return null;
    const o = objectif(ville.slug, ev);
    if (o) {
      const manque = o.reste === 1 && ['quartier', 'theme'].includes(badgeKind(o.id)) ? new Set(await cityReferenceCafeIds(db, ville.id)) : null;
      const cafe = manque && cafes.find((c) => c.status === 'published' && !seen.has(c.id) && cafeObjectiveIds({ ...c, inReference: manque.has(c.id) }).includes(o.id));
      return { kind: 'objectif', id: o.id, info: o.i, name: stickerName(o.i), reste: o.reste, p: o.p, sticker: badgeArtSrc(o.id) ?? null, cafe: cafe || null };
    }
    return journal.length ? null : { kind: 'premier', woffees: FIRST_STAMP_WOFFEES };
  })();
  // Une adresse n'apparaît qu'une fois : le magazine laisse au rappel le café qui manque ; une envie, déjà choisie pour ce membre, passe avant lui.
  const manquant = rappel?.kind === 'objectif' ? rappel.cafe?.id : undefined, autre = (c: AccueilCafe) => c.id !== manquant;
  // Une photo de Quentin à la une ce jour-là l'est pour tout le monde, adresse déjà visitée ou non ; à défaut, une adresse inédite.
  const jour = couvertures(e, autre)[0] ?? null, inedite = (c: AccueilCafe) => autre(c) && !c.photo?.maison && !seen.has(c.id);
  const couverture = jour?.cafe.photo?.maison ? jour : couvertures(e, inedite).find((x) => inedite(x.cafe)) ?? jour;
  const haut = une === 'dhab' ? [envies!.dhab.cafeId, envies!.different?.cafeId, envies!.surprise?.cafeId] : une === 'carnet' ? [dernier.cafeId] : [couverture?.cafe.id];
  if (rappel?.kind === 'objectif' && rappel.cafe) { if (haut.includes(rappel.cafe.id)) rappel.cafe = null; else haut.push(rappel.cafe.id); }

  // « À deux pas » se calcule sur l'appareil : la liste part vers lui, sa position ne revient jamais.
  const deuxPas: (Pres & { id: string })[] = !r.pres ? [] : cafes.flatMap((c) => {
    const bon = bons.filter((b) => b.cafeId === c.id && bonState(b, now) === 'active').sort((a, b) => +(b.endsAt ?? Infinity) - +(a.endsAt ?? Infinity) || 0)[0]; // le plus durable : l'adresse reste signalée tant qu'un bon y vaut
    const garde = favs.some((f) => f.cafeId === c.id) && !seen.has(c.id);
    if (!bon && !garde) return [];
    return [{ id: c.id, name: c.name, href: `/fr/${c.countrySlug}/${c.citySlug}/${c.slug}/`, lat: c.lat, lon: c.lon, hours: c.times, bon: !!bon, ends: bon?.endsAt ? +bon.endsAt : null, garde }];
  });
  return {
    une, masquee: !!r.masquee && !!possibles, prenom: (me.publicName || me.name || '').trim().split(/\s+/)[0] || null, couverture,
    envies: envies && { ...envies, phrase: kind ? habituel(kind, now, ville.timezone) : null }, tampon, rappel, progres, deuxPas,
    ...suite(e, haut.filter((id): id is string => !!id)),
  };
}
export type AccueilMembre = Awaited<ReturnType<typeof accueilMembre>>;
