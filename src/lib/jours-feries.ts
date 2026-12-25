const plus = (day: string, n: number) => new Date(Date.parse(`${day}T12:00:00Z`) + n * 864e5).toISOString().slice(0, 10);

/** Jours fériés légaux belges d'une année : date et nom. Pâques par l'algorithme de Meeus. */
export function feries(year: number): [string, string][] {
  const a = year % 19, b = Math.floor(year / 100), c = year % 100, h = (19 * a + b - Math.floor(b / 4) - Math.floor((b - Math.floor((b + 8) / 25) + 1) / 3) + 15) % 30, l = (32 + 2 * (b % 4) + 2 * Math.floor(c / 4) - h - (c % 4)) % 7, m = Math.floor((a + 11 * h + 22 * l) / 451), n = h + l - 7 * m + 114;
  const paques = `${year}-${String(Math.floor(n / 31)).padStart(2, '0')}-${String((n % 31) + 1).padStart(2, '0')}`;
  return [[`${year}-01-01`, 'Nouvel An'], [plus(paques, 1), 'lundi de Pâques'], [`${year}-05-01`, 'fête du Travail'], [plus(paques, 39), 'Ascension'], [plus(paques, 50), 'lundi de Pentecôte'], [`${year}-07-21`, 'fête nationale'], [`${year}-08-15`, 'Assomption'], [`${year}-11-01`, 'Toussaint'], [`${year}-11-11`, 'Armistice'], [`${year}-12-25`, 'Noël']];
}
