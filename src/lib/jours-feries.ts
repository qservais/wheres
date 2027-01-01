const plus = (day: string, n: number) => new Date(Date.parse(`${day}T12:00:00Z`) + n * 864e5).toISOString().slice(0, 10);

export const BELGIQUE = 'belgique';
type Fetes = (y: number, paques: string) => [string, string][];
/** Les fériés d'un pays, par le slug de `countries`. */
const PAYS: Record<string, Fetes> = {
  [BELGIQUE]: (y, p) => [[`${y}-01-01`, 'Nouvel An'], [plus(p, 1), 'lundi de Pâques'], [`${y}-05-01`, 'fête du Travail'], [plus(p, 39), 'Ascension'], [plus(p, 50), 'lundi de Pentecôte'], [`${y}-07-21`, 'fête nationale'], [`${y}-08-15`, 'Assomption'], [`${y}-11-01`, 'Toussaint'], [`${y}-11-11`, 'Armistice'], [`${y}-12-25`, 'Noël']],
  // Algemene termijnenwet, art. 3 (wetten.overheid.nl/BWBR0002448), sans le Vendredi saint, que la loi n'assimile à un férié que pour ses délais.
  // Le 5 mai y est chaque année, même s'il n'est chômé partout que tous les cinq ans : un férié sans annonce se dit « à confirmer », jamais « fermé ».
  'pays-bas': (y, p) => [[`${y}-01-01`, 'Nouvel An'], [plus(p, 1), 'lundi de Pâques'], [new Date(`${y}-04-27T12:00:00Z`).getUTCDay() ? `${y}-04-27` : `${y}-04-26`, 'fête du Roi'], [`${y}-05-05`, 'fête de la Libération'], [plus(p, 39), 'Ascension'], [plus(p, 50), 'lundi de Pentecôte'], [`${y}-12-25`, 'Noël'], [`${y}-12-26`, 'lendemain de Noël']],
};

/** Jours fériés légaux d'une année dans un pays : date et nom, dans l'ordre. Un pays sans liste n'en a aucun : on n'en invente pas. Pâques par l'algorithme de Meeus. */
export function feries(year: number, pays = BELGIQUE): [string, string][] {
  if (!Object.hasOwn(PAYS, pays)) return [];
  const a = year % 19, b = Math.floor(year / 100), c = year % 100, h = (19 * a + b - Math.floor(b / 4) - Math.floor((b - Math.floor((b + 8) / 25) + 1) / 3) + 15) % 30, l = (32 + 2 * (b % 4) + 2 * Math.floor(c / 4) - h - (c % 4)) % 7, m = Math.floor((a + 11 * h + 22 * l) / 451), n = h + l - 7 * m + 114;
  const paques = `${year}-${String(Math.floor(n / 31)).padStart(2, '0')}-${String((n % 31) + 1).padStart(2, '0')}`;
  return PAYS[pays](year, paques).sort(([x], [z]) => x.localeCompare(z));
}
