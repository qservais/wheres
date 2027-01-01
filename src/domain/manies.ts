// « Comme d’hab ? », phase 5 (issue 193) : « Mes petites manies », le mois du membre raconté avec ses seuls chiffres. Lecture seule, privé.
// Une manie n'est dite que si elle est fiable : assez de données (MIN) et une seule en tête. Chaque part porte son dénominateur.
// Aucune position, aucune comparaison avec d'autres membres, rien dans la mesure d'audience. Détail : docs/comme-dhab.md.
import { eq } from 'drizzle-orm';
import type { Db } from '../db/client';
import { cafes, cities, visits } from '../db/schema';
import { local } from '../lib/open-status';
import { DRINKS } from './collection';
import type { YearVisit } from './year';

export type MonthVisit = Omit<YearVisit, 'createdAt'> & { /** Fuseau de la ville du café. Absent : Bruxelles. */ timezone?: string };
/** En dessous de trois données, une part ne veut rien dire : la manie n'est pas annoncée. */
export const MIN = 3;
/** Créneaux d'un tampon, à l'heure de la ville du café : [début en minutes, phrase]. */
export const CRENEAUX: [number, string][] = [[0, 'Le matin'], [12 * 60, 'Le midi'], [14 * 60, 'L’après-midi'], [18 * 60, 'Le soir']];

/** `n` sur `sur` : la part et son dénominateur, toujours ensemble. */
export interface Part<K = string> { key: K; n: number; sur: number }
const part = <K>(keys: K[]): Part<K> | null => {
  if (keys.length < MIN) return null;
  const counts = keys.reduce((m, k) => m.set(k, (m.get(k) ?? 0) + 1), new Map<K, number>());
  const [a, b] = [...counts].sort((x, y) => y[1] - x[1]);
  return a[1] > (b?.[1] ?? 0) ? { key: a[0], n: a[1], sur: keys.length } : null; // égalité en tête : rien
};
export const pct = (p: { n: number; sur: number }) => Math.round((100 * p.n) / p.sur);
export const monthLabel = (month: string) => new Date(`${month}-01T12:00:00Z`).toLocaleDateString('fr-BE', { month: 'long', year: 'numeric', timeZone: 'UTC' });

/** Le mois `month` (AAAA-MM) dans le journal `all` (tout l'historique : il dit aussi quels cafés sont nouveaux). */
export function manies(month: string, all: MonthVisit[]) {
  // Un souvenir sans date n'est d'aucun mois (son jour stocké est celui de la saisie).
  const dated = all.filter((v) => v.retro !== 'unknown'), mine = dated.filter((v) => v.visitedOn.startsWith(month));
  const before = new Set(dated.filter((v) => v.visitedOn < month).map((v) => v.cafeId)), ids = new Set(mine.map((v) => v.cafeId));
  // Quartier : seulement un passage daté au jour. Heure : seulement un tampon confirmé sur place le jour même.
  const days = mine.filter((v) => v.retro !== 'month');
  const hours = days.flatMap((v) => { const l = v.confirmation === 'confirmed' && v.confirmedAt ? local(v.confirmedAt, v.timezone) : null; return l && l.day === v.visitedOn ? [l.min] : []; });
  const boisson = part(mine.flatMap((v) => v.drink ?? []));
  const quartier = part(days.map((v) => v.quartier ?? ''));
  return {
    month,
    /** Passages datés du mois, toutes natures. 0 : mois vide. */
    passages: mine.length,
    cafes: ids.size,
    /** Cafés qui n'étaient pas dans le passeport avant ce mois. */
    nouveaux: [...ids].filter((id) => !before.has(id)).length,
    /** « Autre » en tête ne nomme aucune boisson. */
    boisson: boisson && boisson.key !== 'autre' ? { ...boisson, label: DRINKS[boisson.key] } : null,
    /** Passages datés au jour : le dénominateur du quartier. Un café sans quartier y compte, et n'est jamais annoncé. */
    jours: days.length,
    quartier: quartier?.key ? quartier : null,
    creneau: part(hours.map((m) => CRENEAUX.findLast(([from]) => m >= from)![1])),
  };
}
export type Manies = ReturnType<typeof manies>;

/** Ce que le partage propose par défaut : des chiffres et une boisson. Jamais un café, une adresse, un quartier, une heure ni un nom. */
export function shareText(m: Manies) {
  const s = (n: number, one: string) => `${n} ${one}${n > 1 ? 's' : ''}`;
  const label = monthLabel(m.month);
  return `Mon mois ${/^[ao]/.test(label) ? 'd’' : 'de '}${label} en cafés : ${s(m.passages, 'passage')} dans ${s(m.cafes, 'café')}${m.nouveaux ? `, dont ${m.nouveaux} ${m.nouveaux > 1 ? 'nouveaux' : 'nouveau'}` : ''}.${m.boisson ? ` Ma boisson du mois : ${m.boisson.label.toLowerCase()}.` : ''}`;
}

/** Le mois demandé, borné : ni futur, ni mal écrit. Défaut : le mois en cours à Bruxelles. */
export const pickMonth = (asked: string | null, now: Date) => { const cur = local(now).day.slice(0, 7); return asked && /^\d{4}-(0[1-9]|1[0-2])$/.test(asked) && asked <= cur ? asked : cur; };

/** La feuille d'un mois : ses chiffres, ses manies nettes, et les mois voisins. */
export function monthStory(journal: MonthVisit[], asked: string | null, now: Date) {
  const cur = pickMonth(null, now), month = pickMonth(asked, now);
  // Les mois voisins qui ont quelque chose à raconter, et toujours le mois en cours.
  const months = [...new Set([...journal.filter((v) => v.retro !== 'unknown').map((v) => v.visitedOn.slice(0, 7)).filter((x) => x <= cur), cur])].sort();
  const m = manies(month, journal), s = (n: number, one: string, many = `${one}s`) => (n > 1 ? many : one);
  const figures = [
    [m.passages, s(m.passages, 'passage')],
    [m.cafes, s(m.cafes, 'café différent', 'cafés différents')],
    ...(m.nouveaux ? [[m.nouveaux, s(m.nouveaux, 'nouveau café', 'nouveaux cafés')]] : []),
  ] as [number, string][];
  // Chaque part dit son dénominateur : « 4 de tes 6 boissons notées, soit 67 % ».
  const of = (p: { n: number; sur: number }, what: string) => `${p.n} de tes ${p.sur} ${what}, soit ${pct(p)} %`;
  const lines = [
    m.boisson && { id: 'boisson', t: 'Ta boisson du mois', v: m.boisson.label, d: of(m.boisson, 'boissons notées') },
    m.quartier && { id: 'quartier', t: 'Ton quartier', v: m.quartier.key, d: of(m.quartier, m.jours === m.passages ? 'passages' : 'passages datés au jour') },
    m.creneau && { id: 'creneau', t: 'Ton créneau', v: m.creneau.key, d: of(m.creneau, 'tampons sur place') },
  ].flatMap((l) => l || []);
  return { month, cur, prev: months.findLast((x) => x < month), next: months.find((x) => x > month), label: monthLabel(month), m, figures, lines };
}

export async function loadJournal(db: Db, userId: string): Promise<MonthVisit[]> {
  return db.select({
    cafeId: visits.cafeId, cafe: cafes.name, quartier: cafes.quartier, visitedOn: visits.visitedOn, confirmation: visits.confirmation,
    retro: visits.retro, drink: visits.drink, confirmedAt: visits.confirmedAt, timezone: cities.timezone,
  }).from(visits).innerJoin(cafes, eq(cafes.id, visits.cafeId)).innerJoin(cities, eq(cities.id, cafes.cityId)).where(eq(visits.userId, userId));
}
