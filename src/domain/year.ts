// « Ton année en cafés » : l'année civile en cours (heure de Bruxelles) racontée avec les seuls chiffres du membre. Lecture seule.
// Une visite est « de l'année » par son jour de visite ; un souvenir sans date n'y entre pas (son jour stocké est celui de la saisie).
// Une donnée absente vaut null ou 0 et son écran n'existe pas ; un « le plus » à égalité n'est pas annoncé. Aucune comparaison avec d'autres membres.
// Stickers secrets : seules leurs dates sont lues, jamais leur identité : rien ici ne peut les nommer.
import { and, eq, gte, lte } from 'drizzle-orm';
import type { Db } from '../db/client';
import { cafes, secretStickers, userBadges, visits } from '../db/schema';
import { DRINKS, type Drink } from './collection';
import { plural } from './passport';
import { localParts, todayInBrussels } from './secret-stickers';
import { confirmedDay, weeklyStreak } from './streak';

export interface YearVisit {
  cafeId: string; cafe: string; quartier: string | null; visitedOn: string;
  confirmation: 'declared' | 'confirmed'; retro: 'day' | 'month' | 'unknown' | null; drink: Drink | null;
  confirmedAt: Date | null; createdAt: Date;
}

/** Nombre de boissons notées dans l'année en dessous duquel « ta boisson la plus prise » ne dit rien. */
export const DRINK_MIN = 3;

const tally = <K>(keys: K[]) => keys.reduce((m, k) => m.set(k, (m.get(k) ?? 0) + 1), new Map<K, number>());
/** Le premier d'un décompte, seulement s'il est seul en tête. */
const soleTop = <K>(counts: Map<K, number>) => {
  const [a, b] = [...counts].sort((x, y) => y[1] - x[1]);
  return a && a[1] > (b?.[1] ?? 0) ? { key: a[0], n: a[1] } : null;
};
const inYear = (at: Date, year: number) => localParts(at).day.startsWith(`${year}-`);

/** Chiffres de l'année `year` à `today` (jour civil de Bruxelles). `secrets` : dates d'obtention seulement. */
export function yearInCafes(year: number, today: string, all: YearVisit[], badges: { badgeId: string; awardedAt: Date }[], secrets: Date[]) {
  const mine = all.filter((v) => v.retro !== 'unknown' && v.visitedOn.startsWith(`${year}-`))
    .sort((a, b) => a.visitedOn.localeCompare(b.visitedOn) || +(a.confirmedAt ?? a.createdAt) - +(b.confirmedAt ?? b.createdAt));
  const confirmed = mine.filter((v) => v.confirmation === 'confirmed');
  const name = new Map(mine.map((v) => [v.cafeId, v.cafe]));
  const month = (v: YearVisit) => v.visitedOn.slice(0, 7);

  const top = soleTop(tally(mine.map((v) => v.cafeId)));
  const months = tally(mine.map(month));
  const busiest = months.size > 1 ? soleTop(months) : null; // un seul mois : rien à comparer
  const drinks = mine.flatMap((v) => v.drink ?? []);
  const drink = drinks.length >= DRINK_MIN ? soleTop(tally(drinks)) : null;
  // Série : semaines validées par une visite confirmée, jour de confirmation dans l'année (même règle que la série du passeport).
  const streak = weeklyStreak(confirmed.map(confirmedDay).filter((d) => d.startsWith(`${year}-`)), today).best;
  // Premier café : un souvenir daté au mois près n'est le premier que si rien d'autre ne tombe ce mois-là.
  const first = mine[0] && (mine[0].retro !== 'month' || mine.every((v) => v.cafeId === mine[0].cafeId || month(v) !== month(mine[0]))) ? mine[0] : null;

  return {
    year,
    /** Passages datés de l'année, toutes natures (confirmés, déclarés, souvenirs). 0 : état vide. */
    visits: mine.length,
    cafes: name.size,
    /** Tampons : visites confirmées sur place, elles seules. */
    stamps: confirmed.length,
    quartiers: [...new Set(mine.flatMap((v) => v.quartier ?? []))].sort((a, b) => a.localeCompare(b, 'fr')),
    /** Stickers obtenus dans l'année, du plus récent au plus ancien. */
    stickers: badges.filter((b) => inYear(b.awardedAt, year)).sort((a, b) => +b.awardedAt - +a.awardedAt).map((b) => b.badgeId),
    secrets: secrets.filter((at) => inYear(at, year)).length,
    /** Café le plus fréquenté : au moins deux passages, et seul en tête. */
    top: top && top.n > 1 ? { cafe: name.get(top.key)!, n: top.n } : null,
    month: busiest ? { month: Number(busiest.key.slice(5)), n: busiest.n } : null,
    /** Plus longue série de semaines ; une seule semaine n'est pas une série. */
    streak: streak > 1 ? streak : 0,
    /** « Autre » en tête ne nomme aucune boisson : pas d'écran. */
    drink: drink && drink.key !== 'autre' ? { id: drink.key, n: drink.n } : null,
    first: first ? { cafe: first.cafe, on: first.visitedOn, monthOnly: first.retro === 'month', kind: first.retro ? 'souvenir' as const : first.confirmation } : null,
  };
}
export type Year = ReturnType<typeof yearInCafes>;

export async function loadYear(db: Db, userId: string, now = new Date()): Promise<Year> {
  const today = todayInBrussels(now), year = Number(today.slice(0, 4));
  const [rows, badges, secrets] = await Promise.all([
    db.select({
      cafeId: visits.cafeId, cafe: cafes.name, quartier: cafes.quartier, visitedOn: visits.visitedOn, confirmation: visits.confirmation,
      retro: visits.retro, drink: visits.drink, confirmedAt: visits.confirmedAt, createdAt: visits.createdAt,
    }).from(visits).innerJoin(cafes, eq(cafes.id, visits.cafeId))
      .where(and(eq(visits.userId, userId), gte(visits.visitedOn, `${year}-01-01`), lte(visits.visitedOn, `${year}-12-31`))),
    db.select({ badgeId: userBadges.badgeId, awardedAt: userBadges.awardedAt }).from(userBadges).where(eq(userBadges.userId, userId)),
    db.select({ awardedAt: secretStickers.awardedAt }).from(secretStickers).where(eq(secretStickers.userId, userId)),
  ]);
  return yearInCafes(year, today, rows, badges, secrets.map((s) => s.awardedAt));
}

// Un écran par donnée présente. n : chiffre qui se compte ; name : un nom (café, mois, boisson) ; recap : son libellé dans le récapitulatif.
export interface YearScreen { id: string; title: string; mascot: string; n?: number; name?: string; unit: string; note?: string; recap?: string }
/** L'année en écrans, son récapitulatif et le texte à partager : jamais une page personnelle. `stickerCount` : publics et secrets. */
export function yearStory(y: Year, stickerCount: number) {
  const month = (m: number) => new Date(Date.UTC(y.year, m - 1, 1)).toLocaleDateString('fr-BE', { month: 'long', timeZone: 'UTC' });
  const firstOn = y.first && new Date(`${y.first.on}T12:00:00Z`).toLocaleDateString('fr-BE', { ...(y.first.monthOnly ? {} : { day: 'numeric' }), month: 'long', timeZone: 'UTC' });

  const candidates: (YearScreen | false | null)[] = [
    y.visits > 0 && { id: 'cafes', title: 'Tes cafés', mascot: '20-cups', n: y.cafes, unit: y.cafes > 1 ? 'cafés différents' : 'café', recap: y.cafes > 1 ? 'cafés différents' : 'café',
      note: y.visits > 1 ? `${y.visits} passages dans ton passeport cette année, tampons, visites notées et souvenirs datés confondus.` : '1 passage dans ton passeport cette année.' },
    y.stamps > 0 && { id: 'tampons', title: 'Tes tampons', mascot: '07-check-in', n: y.stamps, unit: y.stamps > 1 ? 'tampons confirmés sur place' : 'tampon confirmé sur place',
      recap: y.stamps > 1 ? 'tampons sur place' : 'tampon sur place', note: 'Ta présence au comptoir, vérifiée à chaque fois.' },
    y.quartiers.length > 0 && { id: 'quartiers', title: 'Tes quartiers', mascot: '03-orient', n: y.quartiers.length, unit: y.quartiers.length > 1 ? 'quartiers explorés' : 'quartier exploré',
      recap: y.quartiers.length > 1 ? 'quartiers' : 'quartier' },
    stickerCount > 0 && { id: 'stickers', title: 'Tes stickers', mascot: '08-collection', n: stickerCount, unit: stickerCount > 1 ? 'stickers gagnés' : 'sticker gagné',
      recap: stickerCount > 1 ? 'stickers' : 'sticker', note: y.secrets ? `Dont ${plural(y.secrets, 'sticker secret', 'stickers secrets')}.` : undefined },
    y.top && { id: 'comptoir', title: 'Ton café le plus fréquenté', mascot: '06-favorite', name: y.top.cafe, unit: `${y.top.n} passages cette année`, recap: 'le plus fréquenté' },
    y.month && { id: 'mois', title: 'Ton mois le plus actif', mascot: '09-milestone', name: month(y.month.month), unit: `${y.month.n} passages`, recap: 'mois le plus actif' },
    y.streak > 0 && { id: 'serie', title: 'Ta plus longue série', mascot: '21-cycling', n: y.streak, unit: 'semaines de série', recap: 'semaines de série',
      note: 'Chaque semaine validée par un tampon confirmé sur place.' },
    y.drink && { id: 'boisson', title: 'Ta boisson la plus prise', mascot: '18-latte', name: DRINKS[y.drink.id], unit: `notée ${y.drink.n} fois cette année`, recap: 'boisson la plus prise' },
    y.first && { id: 'premier', title: 'Ton premier café de l’année', mascot: '01-discover', name: y.first.cafe, unit: `${y.first.monthOnly ? 'en' : 'le'} ${firstOn}` },
  ];
  const screens = candidates.filter((s): s is YearScreen => !!s);
  const figures = screens.flatMap((s) => (s.recap && s.n !== undefined ? [[String(s.n), s.recap]] : []));
  const names = screens.flatMap((s) => (s.recap && s.name ? [[s.name, s.recap]] : []));
  return { screens, figures, names, shareText: `Mon année ${y.year} en cafés : ${figures.slice(0, 3).map((r) => r.join(' ')).join(', ')}.` };
}
