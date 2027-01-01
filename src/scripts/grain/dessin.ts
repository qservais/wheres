// Les contours d'origine (public/brand/mascots), pièce par pièce. Là où une pièce en cachait une autre, le trait est complété dessous.
// Le corps vient de 16-approved ; chaque main et chaque objet, du dessin où on le voit.
import { ENCRE, PAPIER, type P, type Place, borne, dans, peindre, piece, place, ruban } from './moteur';


/** Un personnage tel qu'un dessin le montre : ses contours, son axe, ses points d'attache. */
export interface Modele { corps: string; peau: string; sillon: string; oeilG: string; oeilD: string; casquette: string[]; sac: string[]; bas: number; axe: number; haut: number; yeux: number[][]; nuque: number[]; dos: number[]; /** -1 : tourné vers la droite */ sens?: number }
/** Penché sur son passeport (07-check-in). */
export const PENCHE: Modele = {
  corps: 'M97.42 112.37 L97.96 108.72 C99.25 99.89 104.8 86.7 111.22 77.27 L115.09 71.6 C124 60 134 51.5 146 51 C162 50.6 178 66 189 81 C195 90 200 99 203 109.4 C205 116 206.6 124 206 130 C205.3 140 203.6 151 201.5 157.8 C200 162 198 165 196.14 167.72 C186 182 170 190.6 150 190.5 C132 190 119 176 108.24 162.05 C102.87 155.02 96.81 136.2 96.54 125.69 C96.4 120 96.6 117 97.42 112.37 Z',
  peau: 'M114.32 160.43 C100.59 141.65 98.24 116.71 108 93.33 C113.59 79.94 122.14 68.77 130.59 63.8 C136 59 141 56.6 147 56.6 C158 56.8 165 66 171.87 73.99 C175.38 76.06 186.09 85.6 186.09 86.66 C186.09 87.1 187.1 88.96 188.34 90.79 C191.7 95.77 196.75 106.69 198.74 113.3 C203.55 129.25 200 150.88 191.04 160.17 C181 174 168 184.6 150 184.6 C134 184.4 123 172 114.32 160.43 Z',
  sillon: 'M167.29 79.59 C166.55 80.48 159.99 94.97 156.11 104.29 C147.51 124.89 140.54 149 139.67 161.06 C139.2 167 139.3 173 140 178 C140.6 180.5 142.2 180.5 142.6 178 C143 172 144 167.5 145.25 161.2 C145.59 159.29 146.61 154.93 149.77 141.83 C152.81 129.22 155.44 120.59 159.37 110.31 C163.67 99.08 169.47 81.67 169.49 79.98 C169.49 78.37 168.46 78.18 167.29 79.59 Z',
  oeilG: 'M122.85 100.32 C121.51 98.71 122.82 94.12 124.7 93.75 C128.17 93.09 129.25 98.09 126.17 100.53 C124.57 101.81 124.06 101.78 122.85 100.32 Z',
  oeilD: 'M139.24 103.79 C137.52 102.83 137.45 98.9 139.12 97.23 C141.78 94.57 144.51 96.61 143.7 100.64 C143.12 103.56 141.22 104.9 139.24 103.79 Z',
  casquette: ['M115.09 71.6 L111.73 68.58 C106.39 63.79 105.62 62.79 104.33 58.98 C102.71 54.24 102.79 51.86 104.65 48.8 C108.31 42.8 117.74 41.03 128.79 44.28 C132.7 45.43 137.96 46.54 140.47 46.75 C144.81 47.11 145.19 46.99 148.08 44.39 C157.13 36.2 168.74 32.74 178.68 35.24 C181.33 35.91 182.47 35.91 183.14 35.24 C185.37 33 192.85 36.73 192.23 39.78 C192.08 40.54 193.3 42.08 195.2 43.54 C206.12 51.96 210.33 67.46 205.52 81.58 L203.57 87.33 L206.59 93.04 C210.71 100.8 211.12 103.43 208.64 105.92 C207.58 106.98 205.79 107.85 204.65 107.85 C202.96 107.85 202 107.6 201.4 106.6 C197 99 191.7 95.77 188.34 90.79 C187.1 88.96 186.09 87.1 186.09 86.66 C186.09 85.6 175.38 76.06 171.87 73.99 C153.93 63.45 149.36 61.61 141.04 61.61 C135.12 61.61 133.88 61.87 130.59 63.8 C125 67 120 71.5 115.09 71.6 Z',
    'M202.07 89.94 C201.23 88.27 200.3 85.91 200.01 84.7 C199.25 81.53 186.91 69.53 178.98 64.26 C168.29 57.14 162.67 54.61 144.99 48.91 C137.85 46.61 138.5 47.89 146.88 52.54 C162.44 61.2 182.16 75.23 197.15 88.33 C200.41 91.18 203.19 93.39 203.33 93.24 C203.47 93.1 202.9 91.61 202.07 89.94 Z',
    'M202.25 69.27 C202.21 62.36 201.88 60.13 200.49 57.03 C198.85 53.43 191.36 44.62 189.93 44.62 C189.55 44.62 189.25 46.74 189.25 49.34 C189.25 52.39 188.58 55.84 187.37 59.09 L185.47 64.12 L190.72 68.7 C193.61 71.21 197.04 74.62 198.34 76.25 C201.65 80.4 202.3 79.23 202.25 69.27 Z',
    'M185.63 54.36 C187.66 46.52 187.36 43.3 184.43 41.52 C176.35 36.61 161.5 38.47 152.98 45.48 C150.68 47.36 150.47 47.16 157.24 49.35 C163.5 51.37 175.06 57.09 179.55 60.38 C183.11 62.98 183.49 62.6 185.63 54.36 Z'],
  sac: ['M212.97 102.64 C212.97 100.98 218.41 101.21 223.41 103.09 C230.41 105.7 235.7 111.82 238.98 121.1 C240.87 126.4 240.39 130.73 237.77 132.2 C236.82 132.73 236.75 133.5 237.4 136.38 C238.98 143.47 236.42 153.03 231.8 157.3 C225.58 163.03 219.26 165.01 206.67 165.13 L196 166 C186 150 188 118 203.91 112.51 C207 111.5 211 108 212.48 105.02 Z',
    'M213.5 106.2 C222.47 106.26 230.36 112.65 233.49 121 C235.68 126.85 235.56 128.08 232.73 129.07 C229.96 130.03 229.95 130.07 231.68 133.37 C233.36 136.58 233.34 145.14 231.66 149.18 C230.99 150.79 230.33 152.11 230.2 152.11 C230.07 152.11 229.91 149.35 229.86 145.98 C229.57 128.34 218.28 112.14 207.3 113.62 C204.86 113.94 209 108.5 213.5 106.2 Z',
    'M214.15 159.02 C224.54 157.16 227.08 151.34 223.59 137.41 C220.96 126.93 216.26 120.64 209.84 119 C207.6 118.42 205.65 118.08 205.5 118.23 C205.36 118.39 205.59 120.99 206 124.02 C207.11 132.13 204.8 149.47 201.51 157.77 C200.64 159.97 205.92 160.5 214.15 159.02 Z'],
  bas: 188, axe: 150, haut: 135, yeux: [[125, 97.2], [141, 100.2]], nuque: [172, 74], dos: [205, 124],
};

/** L'état du corps à un instant. Tout est relatif au dessin d'origine : à zéro, c'est lui. */
export interface Corps {
  x?: number; y?: number; /** hauteur : 1, tassé dessous, étiré dessus */ h?: number;
  /** penché et courbé, en points au sommet : les pieds restent, la tête part */ penche?: number; courbe?: number;
  /** le visage se tourne : les yeux et le sillon glissent sur le volume */ tourne?: number; leve?: number; regard?: number;
  /** 0 ouvert, 1 fermé */ clin?: number;
  casquette?: { a?: number; y?: number; x?: number }; sac?: { a?: number; h?: number };
}
/** Le corps se plie d'un bloc le long de sa colonne ; il s'élargit quand il se tasse. */
export function plier(c: Corps, m: Modele): Place {
  const { x = 0, y = 0, h = 1, penche = 0, courbe = 0 } = c, gros = (1 - h) * .62;
  return (px, py) => {
    const u = (m.bas - py) / m.haut, v = borne(u, -.1, 1.25), s = 1 + gros * (1 + .4 * Math.sin(Math.PI * borne(u))), e = (px - m.axe) * s;
    const sx = m.axe + penche * v + courbe * v * v, a = Math.atan((penche + 2 * courbe * v) / (m.haut * h));
    return [x + sx + e * Math.cos(a), y + m.bas - (m.bas - py) * h + e * Math.sin(a)];
  };
}
function oeil(m: Modele, i: 0 | 1, clin: number) {
  const [x, y] = m.yeux[i];
  if (clin > .72) return ruban([x - 4.2, y + .2], [x + .2, y + 3.6], [x + 4.4, y + .8], [2.2, 3.1, 2.2]);
  dans(place({ sy: 1 - clin * .8, sx: 1 + clin * .15, autour: [x, y + 1] }), () => peindre(i ? m.oeilD : m.oeilG));
}
/** Le grain sans ses membres : sac, corps, sillon, yeux, casquette. `entre` : ce qui passe derrière le corps mais devant le sac. */
export function grain(c: Corps, { m, dos = true, entre }: { m: Modele; dos?: boolean; entre?: () => void }) {
  const { tourne = 0, leve = 0, regard = 0, clin = 0, casquette: q = {}, sac: s = {} } = c, pli = plier(c, m), k = m.haut / 165, g = m.sens ?? 1;
  if (dos && m.sac.length) dans(pli, () => dans(place({ a: g * (s.a ?? 0), sy: s.h ?? 1, autour: m.dos as P }), () => piece(m.sac[0], ...m.sac.slice(1))));
  entre?.();
  dans(pli, () => {
    peindre(m.corps); peindre(m.peau, PAPIER);
    dans((x, y) => [x + g * k * tourne * (3 + 6 * Math.sin(Math.PI * borne((m.bas - 12 - y) / (m.haut * .81)))), y], () => peindre(m.sillon));
    dans(place({ x: g * k * (tourne * 9 + regard), y: k * leve }), () => { oeil(m, 0, clin); oeil(m, 1, clin); });
    dans(place({ x: g * (q.x ?? 0), y: q.y ?? 0, a: g * (q.a ?? 0), autour: m.nuque as P }), () => piece(m.casquette[0], ...m.casquette.slice(1)));
  });
}
/** Trois éclats de trait, comme dans les dessins : ils sortent du geste et s'effacent en s'éloignant. */
export function eclats(traits: readonly string[], centre: P, force: number, couleur = ENCRE) {
  if (force < .05) return;
  dans(place({ sx: .55 + .45 * force, autour: centre }), () => traits.forEach((d) => peindre(d, couleur)));
}
/** Les mêmes, quand ils entourent une main : chacun grandit depuis son propre milieu, sans traverser le dessin. */
export function eclatsSurPlace(traits: readonly string[], force: number, couleur = ENCRE) {
  if (force < .05) return;
  for (const d of traits) {
    const n = d.match(/-?\d*\.?\d+/g)!.map(Number), milieu = (k: number): number => { const v = n.filter((_, i) => i % 2 === k); return (Math.min(...v) + Math.max(...v)) / 2; };
    dans(place({ sx: force, autour: [milieu(0), milieu(1)] }), () => peindre(d, couleur));
  }
}
