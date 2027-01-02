// Le grain, animé : un seul personnage dessiné avec les contours d'origine de la marque, qui se plie au lieu d'être découpé.
// Aucune image ni masque : à chaque instant, toutes les courbes sont recalculées, du sac jusqu'au bout des doigts.
// Le site le dessine en SVG (lecteur.ts) ; l'app iPhone lit les mêmes instants, calculés d'avance (scripts/grain-export.ts).

export type P = [number, number];
/** Un tracé en coordonnées absolues : M, L, C, Z. */
export type Trace = (string | number)[];
/** Une forme peinte : son contour, sa couleur. */
export type Forme = [d: string, couleur: string];
export type Place = (x: number, y: number) => P;

export const ENCRE = '#1B1714', PAPIER = '#F5EDDA', ROUGE = '#EC4C2F', MIEL = '#F6C32F';
const RAD = Math.PI / 180;
export const borne = (v: number, a = 0, b = 1) => Math.min(b, Math.max(a, v));

const lus = new Map<string, Trace>();
const lire = (d: string): Trace => lus.get(d) ?? lus.set(d, d.match(/[MLCZ]|-?(?:\d*\.)?\d+/g)!.map((s) => (/[A-Z]/.test(s) ? s : +s))).get(d)!;
const r = (v: number) => Math.round(v * 100) / 100;

// ── La feuille : on y pose des formes, à la place courante ──
let feuille: Forme[] = [], ou: Place = (x, y) => [x, y];
export function dessiner(f: () => void): Forme[] { const [a, b] = [feuille, ou], ici: Forme[] = (feuille = []); ou = (x, y) => [x, y]; f(); [feuille, ou] = [a, b]; return ici; }
export function dans(place: Place, f: () => void) { const avant = ou; ou = (x, y) => avant(...place(x, y)); f(); ou = avant; }
export function peindre(d: string | Trace, couleur = ENCRE) {
  const t = typeof d === 'string' ? lire(d) : d; let s = '';
  for (let i = 0; i < t.length;) {
    if (typeof t[i] === 'string') s += t[i++];
    else { const [x, y] = ou(t[i] as number, t[i + 1] as number); s += `${r(x)} ${r(y)} `; i += 2; }
  }
  feuille.push([s, couleur]);
}
/** Entre deux tracés aux mêmes points : `u` à 0, le premier ; à 1, le second. */
export const mele = (a: string, b: string, u: number): Trace => { const z = lire(b); return lire(a).map((v, i) => (typeof v === 'number' ? v + ((z[i] as number) - v) * u : v)); };
/** Un contour et ses jours de papier. */
export const piece = (contour: string, ...jours: string[]) => { peindre(contour); for (const j of jours) peindre(j, PAPIER); };

/** Glisser, tourner, étirer autour d'un point. */
export const place = (o: { x?: number; y?: number; a?: number; sx?: number; sy?: number; autour?: P }): Place => {
  const { x = 0, y = 0, a = 0, sx = 1, sy = sx, autour: [cx, cy] = [0, 0] } = o, c = Math.cos(a * RAD), s = Math.sin(a * RAD);
  return (u, v) => { const p = (u - cx) * sx, q = (v - cy) * sy; return [cx + x + p * c - q * s, cy + y + p * s + q * c]; };
};
export const affine = ([a, b, c, d, e, f]: number[]): Place => (x, y) => [a * x + c * y + e, b * x + d * y + f];

/** Un ovale, avec le même contour libre que les yeux d'origine. */
export function ovale(x: number, y: number, a: number, b: number, couleur = ENCRE, angle = 0) {
  dans(place({ x, y, a: angle, sx: a, sy: b }), () => peindre('M1 0 C1 .55 .55 1 0 1 C-.55 1 -1 .55 -1 0 C-1 -.55 -.55 -1 0 -1 C.55 -1 1 -.55 1 0 Z', couleur));
}

const melange = (a: P, b: P, t: number): P => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t];
/** Un trait à l'encre qui s'épaissit et s'affine : un ruban fermé autour de la courbe, bouts ronds. */
export function ruban(a: P, k: P, b: P, [w0, w1, w2]: [number, number, number], couleur = ENCRE) {
  const n = 6, g: P[] = [], d: P[] = [];
  for (let i = 0; i <= n; i++) {
    const t = i / n, p = melange(a, k, t), q = melange(k, b, t), m = melange(p, q, t), l = Math.hypot(q[0] - p[0], q[1] - p[1]) || 1;
    const w = (t < .5 ? w0 + (w1 - w0) * t * 2 : w1 + (w2 - w1) * (t * 2 - 1)) / 2, nx = -(q[1] - p[1]) / l * w, ny = (q[0] - p[0]) / l * w;
    g.push([m[0] + nx, m[1] + ny]); d.unshift([m[0] - nx, m[1] - ny]);
  }
  const o: Trace = ['M', ...g[0]];
  const suit = (l: P[]) => { for (let i = 0; i < l.length - 1; i++) { const p0 = l[Math.max(0, i - 1)], p1 = l[i], p2 = l[i + 1], p3 = l[Math.min(l.length - 1, i + 2)]; o.push('C', p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6, p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6, ...p2); } };
  // le bout rond : deux points de contrôle dans le prolongement de la courbe
  const bout = (p: P, q: P, vers: P, w: number) => { const l = Math.hypot(...vers) || 1, x = vers[0] / l * w * .67, y = vers[1] / l * w * .67; o.push('C', p[0] + x, p[1] + y, q[0] + x, q[1] + y, ...q); };
  suit(g); bout(g[n], d[0], [b[0] - k[0], b[1] - k[1]], w2); suit(d); bout(d[n], g[0], [a[0] - k[0], a[1] - k[1]], w0);
  peindre([...o, 'Z'], couleur);
}
/** Un membre souple : il garde sa longueur. Plus la main se rapproche de l'épaule, plus le coude ressort. */
export function coude(a: P, b: P, longueur: number, cote: number): P {
  const x = b[0] - a[0], y = b[1] - a[1], d = Math.hypot(x, y) || 1, f = Math.sqrt(Math.max(0, longueur ** 2 - d ** 2)) * .82 * cote;
  return [(a[0] + b[0]) / 2 - y / d * f, (a[1] + b[1]) / 2 + x / d * f];
}
export const membre = (a: P, b: P, longueur: number, cote: number, w: [number, number, number] = [7, 6.6, 7]) => ruban(a, coude(a, b, longueur, cote), b, w);

// ── Le temps ──
/** Une piste : [instant, valeur]. La courbe passe par chaque point sans s'y arrêter, sauf aux sommets, où elle ralentit d'elle-même.
 * Un troisième terme, `1`, marque un choc : on y arrive lancé, on en repart de zéro. */
export type Piste = [t: number, v: number, choc?: 1][];
export function lirePiste(l: Piste, t: number) {
  const n = l.length;
  if (n === 1 || t <= l[0][0]) return l[0][1];
  if (t >= l[n - 1][0]) return l[n - 1][1];
  let i = 0; while (t >= l[i + 1][0]) i++;
  const h = (j: number) => l[j + 1][0] - l[j][0], pente = (j: number) => (l[j + 1][1] - l[j][1]) / h(j);
  const m = (j: number, apres: boolean) => {
    if (j === 0 || j === n - 1) return 0;
    if (l[j][2]) return apres ? 0 : pente(j - 1) * 1.6;
    const p = pente(j - 1), q = pente(j); if (p * q <= 0) return 0;
    const a = 2 * h(j) + h(j - 1), b = h(j) + 2 * h(j - 1); return (a + b) / (a / p + b / q);
  };
  const [t0, v0] = l[i], [, v1] = l[i + 1], e = h(i), u = (t - t0) / e, u2 = u * u, u3 = u2 * u;
  return (2 * u3 - 3 * u2 + 1) * v0 + (u3 - 2 * u2 + u) * e * m(i, true) + (3 * u2 - 2 * u3) * v1 + (u3 - u2) * e * m(i + 1, false);
}
/** 0, monte, redescend. */
export const bosse = (t: number, a: number, b: number, c: number, d = b) => lirePiste([[a, 0], [b, 1], ...(d > b ? [[d, 1] as [number, number]] : []), [c, 0]], t);

/** Ce qui suit avec du retard (la casquette, le sac) : un poids au bout d'un ressort, calculé une fois sur toute la durée. */
export function ressort(cible: (t: number) => number, duree: number, { raideur = 21, frein = .42 } = {}) {
  const pas = 4, n = Math.ceil(duree / pas) + 1, ecart: number[] = [];
  let p = cible(0), v = 0;
  for (let i = 0; i < n; i++) { const c = cible(i * pas); for (let k = 0; k < 2; k++) { const dt = pas / 2000; v += (raideur ** 2 * (c - p) - 2 * frein * raideur * v) * dt; p += v * dt; } ecart.push(p - c); }
  return (t: number) => { const x = borne(t / pas, 0, n - 1), i = Math.min(n - 2, Math.floor(x)); return n < 2 ? 0 : ecart[i] + (ecart[i + 1] - ecart[i]) * (x - i); };
}
