// Ce que le grain sait faire. Chaque geste a une intention, un élan, un temps fort et un retour au calme ; il finit sur le dessin d'origine.
// Les instants sont en millisecondes. `accent` : le déclic, le contact.
import { type Forme, MIEL, PAPIER, type P, type Piste, type Place, ROUGE, borne, bosse, coude, dans, dessiner, lirePiste, mele, membre, ovale, peindre, piece, place, ressort, ruban } from './moteur';
import { type Corps, type Modele, PENCHE, eclats, eclatsSurPlace, grain, plier } from './dessin';
import { GRAINS, OBJETS, type Objet } from './traits';

type Pistes<K extends string> = Record<K, Piste>;
/** Des pistes sur les mêmes instants, écrites en tableau : une ligne par pose, une colonne par grandeur. Une pose marquée `!` est un choc. */
function poses<K extends string>(noms: readonly K[], lignes: [t: number | `${number}!`, ...v: number[]][]): (t: number) => Record<K, number> {
  const p = {} as Pistes<K>;
  noms.forEach((n, i) => { p[n] = lignes.map(([t, ...v]) => (typeof t === 'string' ? [parseFloat(t), v[i], 1] : [t, v[i]])); });
  return (t) => Object.fromEntries(noms.map((n) => [n, lirePiste(p[n], t)])) as Record<K, number>;
}
/** La casquette et le sac suivent le corps, en retard : leur poids vient du mouvement, pas d'une pose écrite à la main. */
function suite(corps: (t: number) => { x: number; y: number; penche: number; courbe: number; h: number }, duree: number, force = 1) {
  const x = ressort((t) => { const c = corps(t); return c.x + c.penche + c.courbe; }, duree, { raideur: 24, frein: .38 });
  const y = ressort((t) => { const c = corps(t); return c.y + 150 * (1 - c.h); }, duree, { raideur: 26, frein: .36 });
  return (t: number): Pick<Corps, 'casquette' | 'sac'> => {
    const dx = x(t) * force, dy = y(t) * force;
    return { casquette: { a: Math.max(-7, Math.min(7, dx * .5)), y: Math.max(-2.4, Math.min(.6, dy * .25)), x: dx * .08 }, sac: { a: dx * .5 + dy * .7, h: 1 + Math.max(-.07, Math.min(.07, dy * .006)) } };
  };
}

/** `enLAir` : il ne touche plus le sol. Le trait de sol reste au sol : il n'est pas dessiné. */
export interface Geste { nom: string; duree: number; accent: number; coupes?: number[]; image: (t: number, enLAir?: boolean) => Forme[] }
let vole = false;
const sol = (f: () => void) => { if (!vole) f(); };
/** Des pieds dessinés d'un seul trait avec le sol : en l'air, il reste deux semelles. */
const pieds = (o: Objet, semelles: P[]) => { if (!vole) return objet(o); for (const [x, y] of semelles) ovale(x, y, 11, 4.2); };

// ── Le photographe (13-photo) ──
const PHOTO = GRAINS.photo;
const APPAREIL = 'M63.36 112 L63.36 105.85 C63.36 100.59 65.17 98.79 71.62 97.6 C75.57 96.87 77.56 96.87 79.42 97.56 C81.56 98.37 84 98.62 88 98.62 L104.4 98.62 C124.33 98.62 124.09 98.49 124.52 108.89 L124.8 115.95 C125.2 124 125 132 124.6 136.8 C124.4 139.2 123 139.33 120 139.33 L70 139.33 C65 139.33 63.6 138 63.5 134 Z';
const CAPOT = 'M118.6 107.73 L118.85 103.83 L108.53 103.27 C102.85 102.96 91.59 102.83 83.51 102.97 L68.82 103.24 L68.57 106.75 C68.32 110.15 68.41 110.3 71.1 110.8 C72.64 111.09 75.59 111.2 77.65 111.06 C81.22 110.81 81.43 110.65 81.67 108.06 L81.94 105.34 L94.05 105.34 L106.18 105.34 L106.18 108.13 C106.18 111.94 106.56 112.15 112.86 111.87 L118.35 111.63 L118.6 107.73 Z';
const BAGUE = 'M98.34 132.25 C111.87 126.1 104.34 105.21 90.13 109.47 C78.52 112.94 78.38 128.53 89.94 132.65 C94.1 134.14 94.21 134.13 98.34 132.25 Z';
const VERRE = 'M89.65 128.83 C84.44 126.73 83.27 119.14 87.56 115.3 C92.66 110.73 100.43 112.91 101.63 119.24 C102.97 126.41 96.5 131.59 89.65 128.83 Z';
const REFLET = 'M91.91 119.18 C93.33 117.67 93.64 116.81 92.99 116.16 C91.54 114.71 88.55 116.77 88.55 119.22 C88.55 121.84 89.42 121.83 91.91 119.18 Z';
const VISEUR = 'M110.1 108.97 C108.74 107.62 109.68 106.18 111.91 106.18 C114.7 106.18 115.46 106.74 114.84 108.36 C114.38 109.56 111.1 109.99 110.1 108.97 Z';
const POING_G = ['M61.6 109.53 C52.5 109.53 44.42 123.81 47.68 134.13 C48.9 139 52.5 143.2 58.5 145.72 C63.73 148.38 68.58 146.65 71.33 141.13 C76 136 79.5 133 79.5 127 C79.5 118 71 109.53 61.6 109.53 Z', 'M65.49 141.4 C65.78 140.91 65.55 139.94 64.96 139.23 C63.72 137.73 65.09 136.44 67.98 136.39 C71.12 136.34 74.28 132.46 74.28 128.64 C74.28 126.17 70.38 122.97 67.35 122.96 C66.55 122.96 65.88 122.61 65.88 122.18 C65.88 120.81 68.97 120.36 71.25 121.39 C75.83 123.48 74.66 118.32 69.89 115.41 C56.19 107.06 44.01 131.42 57.41 140.36 C60.38 142.36 64.57 142.89 65.49 141.4 Z'] as const;
const POING_D = ['M124.8 115.95 L128.91 117.21 L133 118.47 C137 120.2 138.8 122.8 140.54 126.6 C143.38 132.32 143.47 140.3 140.76 145.49 C138.5 150.5 134.5 154.2 129.95 154.64 C126 155.1 122 154.9 119.53 154.14 C118.95 153.95 117.31 152.71 115.89 151.41 C111.39 147.54 109 145.3 108.32 142.69 C105.5 136 106 128 110 122.5 C114 117.3 119 115.2 124.8 115.95 Z', 'M131.3 149.01 C137.39 145.9 139.84 136.58 136.48 129.19 C132.99 121.53 123.47 118.25 117.27 122.59 C114.59 124.47 114.89 126.32 117.86 126.32 C119.2 126.32 120.91 126.55 121.63 126.82 C123.84 127.68 122.22 128.84 118.83 128.84 C116.84 128.84 114.78 129.52 113.34 130.64 C109.17 133.93 111.86 144.79 116.84 144.79 C118.28 144.79 118.77 145.2 118.59 146.26 C118.43 147.22 119.35 148.22 121.28 149.19 C125.07 151.08 127.31 151.05 131.3 149.01 Z'] as const;
const PIED_G = 'M75.6 236.6 C77.4 230.6 84.62 228.49 92.06 228.06 L98.62 227.67 C102 227 106 227.6 107.6 229.4 C108.4 231.6 108.6 234 108.9 236.6 Z', PIED_D = 'M154 236.6 C154.6 232 158.77 228.73 160.54 228.73 C164 227.4 169 227.2 173.56 228.06 C178.28 229.03 183.35 231.89 184.39 234.18 L185.4 236.6 Z';
const SOL = 'M59.6 239.4 C61 237.6 67 236.7 71 236.4 C95 236 118 236.3 140 236.1 C162 235.8 180 236 193.59 235.9 C198.14 235.73 206 237 211 238.4 C212 239.4 170 240 128.4 239.7 C105 239.9 88 239.8 76.8 239.44 C70 239.9 62 240.2 59.6 239.4 Z';
const ECLATS_PHOTO = ['M29.44 109.37 C21.65 107.7 19.76 107.1 19.76 105.5 C19.76 104 22 103.5 30 104.3 C36.5 105 38.7 105.4 38.7 107 C38.7 108.9 35 109.6 29.44 109.37 Z', 'M36 91.4 C27 87 24.6 85 25 83 C25.6 80.9 28.5 81.3 36.5 86 C43.2 90 45 91.6 44.2 93 C43.4 94.2 41 93.8 36 91.4 Z', 'M50 79.6 C46 74.4 43.3 69.5 43.3 67.8 C43.3 65.2 46.6 64.7 48.8 67.6 C52 72 55.8 80 55.5 81.8 C54.9 84 53 83.4 50 79.6 Z'];
/** Des jambes posées : les pieds ne quittent pas leur place, les genoux encaissent. */
function jambes(pli: Place, m: [hanche: P, pied: P][], w: [number, number, number] = [8.6, 8.4, 9.2]) {
  m.forEach(([h, b], i) => membre(pli(...h), b, Math.hypot(b[0] - h[0], b[1] - h[1]) + .2, i ? -1 : 1, w));
}

const photoP = poses(['x', 'y', 'h', 'penche', 'courbe', 'ax', 'ay', 'ar', 'tourne', 'leve'], [
  [0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0],
  [130, 5, 1, .955, 11, 0, 8, 15, 9, .2, 2.5],
  [300, -1, 0, 1.03, -5, -4, 11, -31, -5, -.2, 0],
  [420, -2, 0, 1.012, -9, -4, 9, -30, -2.5, -.28, 0],
  [610, -2, 0, .996, -10, -5, 9, -29.5, -2, -.3, 0],
  ['660!', -2, 0, .975, -11, -6, 9, -28.4, -1.2, -.3, .4],
  [735, 1, 0, 1.02, 1, -2, 13, -34, -9, -.1, -1],
  [880, 1, 0, .986, 3, 1, 1.5, 2.5, 2, .1, .4],
  [1010, -.4, 0, 1.005, -.8, 0, -.4, -.8, -.6, -.03, 0],
  [1125, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0]]);
const photoS = suite((t) => photoP(t), 1125);
function photo(t: number) {
  const q = photoP(t), c: Corps = { ...q, ...photoS(t), clin: Math.max(bosse(t, 60, 112, 172), bosse(t, 560, 610, 760, 670)), regard: lirePiste([[0, 0], [180, -4.5], [420, -2], [800, -2], [1000, 0]], t) };
  const app = place({ x: q.ax, y: q.ay, a: q.ar, autour: [94, 120] }), pli = plier(c, PHOTO), clic = bosse(t, 600, 660, 760);
  sol(() => peindre(SOL));
  const ep = pli(190.5, 141), eg = pli(76.1, 162.2), md = app(137, 151), mg = app(51.2, 141);
  grain(c, { m: PHOTO, entre: () => {
    jambes(pli, [[[106.4, 205.3], [103, 230]], [[161.6, 204.3], [165, 230]]]);
    peindre(PIED_G); peindre(PIED_D);
    ruban(eg, [eg[0] - 24 - .1 * q.ay, Math.max(mg[1], eg[1]) + 4], mg, [6, 5.6, 6]);
  } });
  // le coude droit pend sous l'appareil, puis remonte avec lui
  ruban(ep, [(ep[0] + md[0]) / 2 + 2, Math.max(ep[1], md[1]) + 31 + .22 * q.ay], md, [7.4, 6.6, 8]);
  dans(app, () => {
    piece(APPAREIL, CAPOT);
    const o = place({ sx: 1 + .05 * clic, autour: [93, 121] });
    dans(o, () => { peindre(BAGUE, PAPIER); });
    dans(place({ sx: 1 - .34 * clic, autour: [93, 121] }), () => { peindre(VERRE); peindre(REFLET, PAPIER); });
    peindre(VISEUR);
    dans(place({ y: 2.2 * clic, a: 4 * clic, autour: [64, 128] }), () => piece(...POING_G));
    piece(...POING_D);
  });
  // l'éclair du déclic, puis les trois traits du dessin, qui restent
  const e = bosse(t, 640, 672, 800);
  if (e > .06) dans(app, () => dans(place({ x: 74, y: 90, a: 14 + 20 * (1 - e), sx: e }), () => { peindre('M0 -25 C2 -8 5 -4 21 -2 C6 2 3 6 1 23 C-2 7 -5 3 -21 1 C-6 -3 -3 -7 0 -25 Z'); peindre('M0 -16 C1.4 -5 3.6 -2.6 13 -1.3 C4 1.2 2 4 .6 14.6 C-1.4 4.6 -3.4 2 -13 .6 C-4 -1.8 -2 -4.6 0 -16 Z', MIEL); }));
  eclats(ECLATS_PHOTO, [70, 112], lirePiste([[0, 1], [90, 0], [655, 0], [735, 1.16], [860, 1]], t));
}

// ── Le coup de tampon (07-check-in) ──
const PASSEPORT = 'M144.2 221.6 C140.08 220.84 129.04 219.27 119.7 218.13 C110.35 216.98 100.57 215.75 97.97 215.38 C95.03 214.97 92.66 215.02 91.75 215.5 C89.6 216.64 82.17 216.37 79.61 215.07 C76.51 213.49 58.17 211.84 34.34 210.99 C17.53 210.39 17.1 210.31 16.09 207.63 C15.15 205.16 15.85 203.19 19.4 198.34 C24.94 190.78 32.33 179.45 37.63 170.4 C43.67 160.08 44.63 159.22 50.12 159.22 C66 158.6 86 160.2 96 163 C100 163.8 102.9 164.69 102.9 164.69 C104.57 165.66 104.65 165.67 107.72 165.05 L117.23 164.4 L126.57 165.39 C131.7 165.93 136.65 166.57 137.56 166.81 L151.05 168.87 C160.57 170.49 170 171.4 176 172.6 C181.5 173.6 182 176 179.6 180.6 C176 187 171 192 168.29 196.87 C166.78 200.19 162.37 210.9 161.11 214.23 C157.81 222.97 155.93 223.79 144.2 221.6 Z';
const PAGES = 'M152.63 213.16 C153.45 210.74 159.24 196.96 161.73 191.49 L164.14 186.23 L170.4 176.2 C162 174.6 152 173.1 146.18 172.29 C141.83 171.66 136.14 170.79 133.53 170.35 C122.17 168.44 113.39 167.9 107.89 168.77 C104.79 169.26 103.3 169.15 102.04 168.33 C94 164.6 74 162.6 60 162.4 C55 162.2 53 161.9 49.29 162.61 C45.45 163.38 45.23 163.56 42.88 168.22 C40.32 173.31 28.9 191.74 24.33 198.19 C21.45 202.25 21.43 204.14 24.31 202.5 C25.55 201.79 30.94 201.52 43.43 201.54 C62.49 201.57 71.76 202.9 80.39 206.85 C84.91 208.92 86 208.97 95.59 207.46 C107.81 205.54 126.62 207.57 145.39 212.84 C152.41 214.81 152.07 214.79 152.63 213.16 Z';
const TRANCHES = ['M154.79 216.72 C156.4 214.21 166.34 190.34 166.29 189.1 C166.24 187.49 162.88 194.19 157.97 205.67 C155.51 211.44 153.26 216.3 152.98 216.47 C152.69 216.65 150.34 216.29 147.74 215.68 C136.48 213.01 119.59 209.91 113.56 209.39 C106.75 208.82 91.25 209.59 91.25 210.5 C91.25 210.78 94.98 211.11 99.53 211.22 C109.72 211.46 145.67 216.32 150.13 218.06 C152.1 218.83 153.74 218.36 154.79 216.72 Z', 'M75.92 208.14 C66.18 205 56.23 203.89 38.45 203.99 C23.27 204.08 19.92 204.35 20.97 205.39 C21.16 205.58 28.59 205.95 37.51 206.22 C46.42 206.49 54.5 206.88 55.48 207.09 C56.46 207.3 60.38 207.65 64.18 207.88 C67.98 208.11 72.52 208.6 74.25 208.97 C79.83 210.13 80.72 209.69 75.92 208.14 Z'];
const PLIURE = 'M86.51 204.77 C86.51 202.25 101.84 170.29 103.05 170.29 C104.43 170.29 104.13 171.14 98.71 182.62 C90.5 200.02 87.9 205.06 87.18 205.06 C86.81 205.06 86.51 204.93 86.51 204.77 Z';
const LIGNES: [number, number, number, number][] = [[77.2, 193.3, 3, 1], [68.1, 191.6, 3.7, 1.1], [56.2, 190.6, 5, 1], [43.6, 190, 3.8, .9], [83, 183.2, 2.6, 1.1], [73, 181.3, 2.4, .8], [65.2, 180.6, 1.6, .8], [48.8, 179, 3, .9], [58, 179.8, 1.6, .8], [88.9, 174.3, 1.2, .7], [51.7, 171.9, 1.3, .8]];
const TABLE = 'M160 203.4 C173 203.3 178 203.3 183.13 203.28 C209.19 203.17 221.18 204.23 218.97 206.43 C218.47 206.93 200.79 207.81 194.79 207.63 C186 207.4 176 207.2 160 207.9 Z';
const MAIN_PAGE = ['M161.18 168.77 C163.4 161.76 177.93 157.77 185.99 161.93 C190.5 164 193.5 167.6 195.53 171.77 C200.07 180.25 186.17 196.06 178.2 191.49 C176.7 190.63 175.64 190.48 174.7 191 C173.96 191.42 172.83 191.55 172.19 191.31 C170 190.6 166 188.6 164.14 186.23 L161.6 183.96 C159.63 182.2 158.97 180.87 158.65 178.01 C158.3 174.6 159.6 171.4 161.18 168.77 Z', 'M184.88 186.11 C190.12 183.56 192.67 177.47 190.57 172.45 C187.99 166.28 178.27 162.48 171.67 165.06 C167.71 166.61 164.44 169.15 165.08 170.18 C165.33 170.59 165.01 171.93 164.36 173.17 C162.97 175.83 162.86 177.72 163.99 179.83 C164.91 181.53 167.57 181.88 168.18 180.36 C168.4 179.82 168.61 180.41 168.64 181.68 C168.79 187.2 173.37 188.38 178.09 184.12 C181.84 180.73 182.55 180.63 180.94 183.75 C178.87 187.76 180.02 188.46 184.88 186.11 Z'] as const;
const SCEAU = ['M124.27 201.49 C123.96 201.17 122.41 200.75 120.83 200.58 C111.02 199.5 104.3 191.52 107.25 184.46 C109.87 178.21 125.46 172.45 130.74 175.79 C132.31 176.77 131.1 177.15 124.83 177.64 C111.58 178.66 105.14 188.12 113.19 194.75 C121.17 201.33 138.73 200.83 144.6 193.85 C148.96 188.67 146.22 182.45 138.24 179.41 C133.31 177.53 135.26 176.03 140.31 177.82 C153.07 182.31 153.89 194.27 141.81 199.47 C137.71 201.23 125.38 202.65 124.27 201.49 Z', 'M128.66 193.51 C126.4 191.71 125.84 191.6 123.12 192.36 C118.28 193.7 117.81 193.49 119.73 190.8 C121.31 188.57 121.35 188.27 120.18 186.98 C117.88 184.43 118.58 183.48 122.45 183.91 C124.96 184.2 126.27 183.98 126.93 183.18 C129.72 179.82 132.31 180.32 132.33 184.24 C132.35 185.62 132.96 186.06 135.51 186.49 C139.47 187.16 139.5 187.89 135.63 189.42 C132.85 190.51 132.62 190.83 132.96 193.1 C133.41 196.17 132.16 196.3 128.66 193.51 Z'];
const TAMPON = ['M66.75 128 L66.75 144.21 L63.04 145.19 C57.55 146.65 54.43 149.96 53.73 155.07 L53.16 159.22 C53 161.4 53.6 162.4 54.48 163.65 C55.14 164.67 57.17 165.91 59.04 166.44 C64.15 167.91 80.37 167.67 86.37 166.04 C90 165 93 163.9 94.6 162.4 C95.1 160.5 94.8 158.6 94.61 156.83 C94.19 148.29 92.04 145.83 83.94 144.65 L80.18 144.11 L80.2 128 Z', 'M63.98 157.58 C68.15 156.34 81.39 156.11 86.07 157.2 L90.46 158.22 L90.46 155.17 C90.46 153.22 89.91 151.56 88.96 150.61 C85.81 147.46 73.84 146.42 65.54 148.59 C59.48 150.16 57.26 152.21 57.26 156.21 C57.26 159.54 57.35 159.55 63.98 157.58 Z', 'M78.83 163.88 C85.87 162.78 88.62 161.8 87.57 160.76 C87.07 160.26 85.85 160.47 84.08 161.38 C82.13 162.38 78.91 162.87 72.67 163.11 C66.89 163.32 64.77 163.62 66.35 164 C69.96 164.86 72.63 164.83 78.83 163.88 Z', 'M63.15 162.25 C65.32 161.27 66 159.52 63.91 160.33 C63.21 160.59 61.79 161.02 60.75 161.28 C59.7 161.54 59.05 162.08 59.29 162.47 C59.87 163.4 60.73 163.35 63.15 162.25 Z'] as const;
const PRISE = ['M66.75 134.09 L63.03 132.24 C50.23 125.82 54.68 107.35 69.55 105.11 C75.53 104.22 82.85 106.74 85.35 110.55 C88.6 114 88.9 119 88.86 121.48 C88.84 125.11 85.79 130.15 82.77 131.56 L80.2 134 Z', 'M67.13 126.14 C67.13 123.24 67.56 123.08 69.51 125.23 C72.97 129.06 77.59 125.54 76.8 119.69 C76.34 116.23 76.4 116.15 78.73 117.4 C80.13 118.14 80.3 118.89 80.06 123.13 C79.74 128.89 81.23 129.79 83.58 125.23 C86.28 120.01 83.49 112.76 77.62 109.73 C74.63 108.18 67.65 108.65 64.67 110.6 C58.5 114.64 57.92 124.89 63.67 128.08 C66.29 129.53 67.14 129.05 67.13 126.14 Z'] as const;
const ECLATS_TAMPON = ['M31.61 113.31 C24.59 112.26 21.56 111.09 21.88 109.54 C22.45 106.76 39.48 109.7 39.48 112.59 C39.48 114.04 37.69 114.21 31.61 113.31 Z', 'M39.41 99.24 C31.29 93.9 29 91.58 30.4 90.14 C31.42 89.09 31.89 89.06 33.64 89.97 C37.94 92.2 46.2 99.33 46.2 100.8 C46.2 103.03 44.61 102.67 39.41 99.24 Z', 'M55.08 91.84 C53.84 90.29 50.11 81.75 49.63 79.37 C48.85 75.5 52.31 75.39 54.08 79.24 C55.43 82.17 58.05 90.43 58.05 91.75 C58.05 93.1 56.14 93.16 55.08 91.84 Z'];
const CONTACT = 440;
// sx, sy : où est le tampon par rapport à sa place dans le dessin (posé sur la page de gauche) ; le sceau est à droite.
const tamponP = poses(['x', 'y', 'h', 'penche', 'courbe', 'sx', 'sy', 'sr', 'tourne', 'leve'], [
  [0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0],
  [120, 1, 1, .965, 6, 1, -2, 2, -3, -.05, 1],
  [290, 2, -1, 1.045, 9, 5, 0, -55, -14, .16, -2],
  [360, 2, -1, 1.05, 8, 6, 8, -60, -9, .22, -1],
  [`${CONTACT}!`, -3, 3, .9, -13, -9, 55, 27, 0, .1, 4],
  [505, -3, 3, .885, -13, -10, 55, 28.6, 0, .08, 4.5],
  [560, -3, 2, .91, -11, -8, 55, 27.5, 0, .08, 4],
  [690, 1, -1, 1.03, 4, 3, 12, -30, -8, .08, 2],
  [830, 1, 0, .99, 1.5, 0, 1, -7, -4, .06, 2.5],
  [930, 0, 0, 1, 0, 0, 0, 0, 0, .05, 2],
  [1040, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0]]);
const tamponS = suite((t) => tamponP(t), 1040, .9);
function tampon(t: number) {
  const q = tamponP(t), pli = plier({ ...q }, PENCHE), presse = bosse(t, CONTACT - 6, 480, 590, 540), c: Corps = { ...q, ...tamponS(t), clin: Math.max(bosse(t, 395, 432, 575, 520), bosse(t, 900, 935, 985)), regard: lirePiste([[0, 0], [200, 1.5], [360, 3], [600, 2.5], [900, 0]], t) };
  grain(c, { m: PENCHE });
  peindre(TABLE);
  // le papier cède sous la gomme, puis se relève
  dans((x, y) => { const d = Math.exp(-(((x - 129) / 34) ** 2) - (((y - 192) / 24) ** 2)); return [x, y + 3.4 * presse * d]; }, () => {
    piece(PASSEPORT, PAGES, ...TRANCHES); peindre(PLIURE);
    for (const [x, y, a, b] of LIGNES) ovale(x, y, a, b, undefined, 4);
    if (t >= CONTACT) for (const d of SCEAU) peindre(d, ROUGE);
  });
  dans(place({ y: 3 * presse + q.y * .4, a: -2 * presse, autour: [172, 180] }), () => piece(...MAIN_PAGE));
  const outil = place({ x: q.sx, y: q.sy, a: q.sr, autour: [74, 160] }), main = outil(86, 116), ep = pli(100, 117);
  const pres = Math.hypot(ep[0] - main[0], ep[1] - main[1]);
  ruban(ep, [(ep[0] + main[0]) / 2 - 6 - Math.max(0, 46 - pres) * .5 * Math.min(1, pres / 20), (ep[1] + main[1]) / 2 + Math.min(26, pres * .42) - (pres < 14 ? pres * .42 : 0)], main, [6.6, 6.4, 6.8]);
  dans(outil, () => {
    dans(place({ sx: 1 + .05 * presse, sy: 1 - .07 * presse, autour: [74, 167] }), () => piece(TAMPON[0], ...TAMPON.slice(1)));
    dans(place({ y: 2.4 * presse }), () => piece(...PRISE));
  });
  eclats(ECLATS_TAMPON, [70, 118], lirePiste([[0, 1], [110, 0], [860, 0], [950, 1.12], [1040, 1]], t));
}

// ── Les gestes des pages ── Ils partent du dessin posé et y reviennent.
const objet = (o: Objet) => { if (o.dedans.length) for (const d of o.dehors) peindre(d, PAPIER); peindre([...o.dehors, ...o.dedans].join(' ')); };
const main = (m: string[]) => piece(m[0], ...m.slice(1));
/** De combien un point du corps a bougé : ce que tient le grain suit le corps. */
const porte = (pli: Place, x: number, y: number) => { const p = pli(x, y); return { x: p[0] - x, y: p[1] - y }; };
const CORPS5 = ['x', 'y', 'h', 'penche', 'courbe'] as const;

// La main au front : il ouvre le bras, se penche pour mieux voir, et rabat la main sur sa visière (17-lookout).
const guetP = poses([...CORPS5, 'mx', 'my', 'ma', 'tourne'], [
  [0, 0, 0, 1, 0, 0, 0, 0, 0, 0],
  [170, 2, 0, .955, 9, 3, -30, 13, -62, .12],
  [235, 1, 0, .985, 3, 1, -27, 5, -56, .02],
  [330, -1, 0, 1.03, -7, -4, -2, -4, -9, -.1],
  ['395!', -1, 0, 1.012, -9, -5, 0, 0, 0, -.18],
  [500, -1, 0, .985, -8, -5, 0, 1, 1, -.24],
  [700, 1, 0, 1, 5, 2, 0, 0, 0, .24],
  [860, 1, 0, .997, 5, 2, 0, 0, 0, .26],
  [1050, 0, 0, 1, 0, 0, 0, 0, 0, 0]]);
const guetS = suite(guetP, 1050);
function auFront(t: number, q: ReturnType<typeof guetP>, extra: Partial<Corps>, trait: number) {
  const O = OBJETS.lookout, m = GRAINS.lookout, c: Corps = { ...q, ...extra }, pli = plier(c, m), ouvre = borne(-q.mx / 30), suit = Math.max(0, 1 - Math.abs(q.my) / 50) * (1 - .5 * ouvre), v = porte(pli, 100, 62), casque = c.casquette ?? {};
  grain(c, { m, entre: () => {
    const a = pli(95, 194), z = 1.6 * (a[1] - 194);
    ruban(a, [68 + a[0] - 95 - z, 213], [97, 234], [8, 7.4, 8.6]); jambes(pli, [[[165, 193], [188, 232]]]);
  } });
  pieds(O.pieds, [[94, 235], [185, 234]]);
  const e = pli(69.5, 122), h = place({ x: q.mx + v.x * suit + (casque.x ?? 0) * suit, y: q.my + (v.y + (q.my < -1.5 ? 0 : casque.y ?? 0)) * suit, a: q.ma, autour: [68, 72] }), p = h(63, 72);
  const loin = Math.min(1, Math.abs(q.my) / 60); // le coude s'ouvre quand la main monte
  const k = coude(e, p, 46, 1);
  const bras: P = [15 + v.x * .6 + (k[0] - 15) * loin, 92 + v.y * .6 + (k[1] - 92) * loin];
  ruban(e, [bras[0] + (30 - bras[0]) * ouvre, bras[1] + (134 - bras[1]) * ouvre], p, [7, 6.2, 6.4]);
  dans(h, () => main(O.paume));
  const f = porte(pli, 190, 155);
  ruban(pli(196.5, 128), pli(202, 140), [199 + f.x, 148 + f.y], [6, 6, 6]);
  dans(place({ x: f.x, y: f.y, a: q.penche * .25, autour: [190, 155] }), () => main(O.poing));
  eclats(O.eclats, [70, 78], trait);
}
function lookout(t: number) {
  const q = guetP(t);
  auFront(t, q, { ...guetS(t), clin: Math.max(bosse(t, 90, 150, 230), .5 * bosse(t, 380, 440, 960, 860)), regard: lirePiste([[0, 0], [180, 2], [430, -2.5], [560, -2.5], [720, 3], [880, 3], [1050, 0]], t) },
    lirePiste([[0, 1], [110, 0], [385, 0], [470, 1.18], [600, 1]], t));
}
// Le salut de l'habitué : il pince la visière, la soulève et s'incline (17-lookout).
const salutP = poses([...CORPS5, 'mx', 'my', 'ma', 'tourne', 'cy', 'ca'], [
  [0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0],
  [180, 1, 0, 1.03, 6, 3, 0, 0, 0, .1, .6, -2],
  [380, -2, 0, .955, -14, -11, 1, -11, 10, -.12, -6, 16],
  [509, -2, 0, .925, -18, -14, 1, -15, 14, -.16, -7, 23],
  [620, -2, 0, .935, -17, -13, 1, -14, 13, -.14, -6.5, 21],
  ['800!', 0, 0, 1.012, 2, 1, 0, 1, 0, .04, .8, -1],
  [900, 0, 0, .99, 1, 1, 0, 0, 0, .02, 0, 0],
  [1050, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0]]);
const salutS = suite(salutP, 1050, .6);
function hatTip(t: number) {
  const q = salutP(t), s = salutS(t);
  auFront(t, q, { sac: s.sac, casquette: { a: q.ca + .3 * (s.casquette?.a ?? 0), y: q.cy }, clin: bosse(t, 300, 400, 760, 640), leve: 2 * bosse(t, 200, 480, 800) },
    lirePiste([[0, 1], [110, 0], [800, 0], [890, 1.16], [1000, 1]], t));
}

// L'étape gagnée : il s'accroupit, saute, retombe sur ses pieds (22-celebrate).
const sautP = poses([...CORPS5, 'gx', 'gy', 'dx', 'dy', 'p', 'tourne'], [
  [0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0],
  [170, 0, 3, .85, 3, 0, 4, 42, -4, 40, 0, .05],
  [334, -1, -15, 1.09, -3, -1, 1, -20, 0, -20, -10, -.05],
  [420, -1, -24, 1.035, -4, -1, -3, -21, 3, -21, -22, -.06],
  ['570!', 0, 0, .98, 0, 0, 1, -6, -1, -6, 0, 0],
  [640, 0, 2, .875, 2, 0, -5, 10, 5, 10, 0, 0],
  [780, 0, 0, 1.035, -2, 0, 1, -6, -1, -6, 0, 0],
  [900, 0, 0, .99, 1, 0, 0, 1, 0, 1, 0, 0],
  [1070, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0]]);
const sautS = suite(sautP, 1070, .8);
function celebrate(t: number) {
  const O = OBJETS.celebrate, m = GRAINS.celebrate, q = sautP(t), c: Corps = { ...q, ...sautS(t), clin: Math.max(bosse(t, 110, 170, 260), bosse(t, 330, 400, 690, 600)), leve: -3 * bosse(t, 250, 360, 560) }, pli = plier(c, m);
  const air = -q.p / 22, pg = place({ x: 5 * air, y: q.p, a: 22 * air, autour: [90, 214] }), pd = place({ x: -5 * air, y: q.p, a: -22 * air, autour: [152, 214] });
  sol(() => dans(place({ sx: 1 - .22 * air, sy: 1, autour: [118, 222] }), () => objet(O.sol)));
  grain(c, { m, entre: () => {
    jambes(pli, [[[97, 188], pg(90, 215)], [[145, 188], pd(152, 215)]], [7.6, 7.4, 8]);
    for (const [p, o] of [[pg, O.piedG], [pd, O.piedD]] as const) dans(p, () => objet(o));
  } });
  const bras = (e: P, k: P, b: P, x: number, y: number, a: number, centre: P, o: string[]) => { // les poings suivent le corps, en retard d'un rien
    const v = porte(pli, ...e), h = place({ x: v.x * .8 + x, y: v.y * .8 + y, a, autour: centre }), p = h(...b), s = pli(...e), bas = Math.max(0, y) / 42;
    ruban(s, [k[0] + v.x + (k[0] < 120 ? -14 : 14) * bas, k[1] + v.y + y * .55], p, [6, 5.8, 6]); dans(h, () => main(o));
  };
  bras([73.5, 128], [64, 122], [61.5, 113], q.gx, q.gy, -q.gy * .5, [55, 101], O.poingG);
  bras([174, 128.5], [184, 124], [189, 118], q.dx, q.dy, q.dy * .5, [198, 107], O.poingD);
  // les traits montent avec les poings et s'ouvrent chacun à sa place : partis du centre, ils passeraient dans les gants
  dans(place({ y: q.y * 1.1 + Math.min(0, q.gy) * .6 }), () => eclatsSurPlace(O.eclats, lirePiste([[0, 1], [110, 0], [330, 0], [430, 1.2], [560, 1.06], [760, 1]], t)));
}

// La nouvelle ville : il se plonge dans sa carte, relève la tête, retourne la carte (03-orient).
const plan3P = poses([...CORPS5, 'cx', 'cy', 'ca', 'tourne', 'leve'], [
  [0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0],
  [210, -1, 1, .955, -7, -5, -1, -5, -2, -.06, 5],
  [330, -1, 1, .95, -7, -5, -1, -6, -3, .12, 5.5],
  [410, 1, -1, 1.045, 5, 3, 0, 7, 2, 0, -4],
  [500, 1, 0, 1.01, 4, 2, 0, 6, 1, 0, -3.5],
  [720, 0, 0, .99, 6, 4, 2, 1, 11, .16, 2],
  [900, 0, 0, .985, -4, -3, -1, 0, -7, -.12, 3],
  [1190, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0]]);
const plan3S = suite(plan3P, 1190);
function orient(t: number) {
  const O = OBJETS.orient, m = GRAINS.orient, q = plan3P(t), c: Corps = { ...q, ...plan3S(t), clin: Math.max(bosse(t, 350, 385, 425), bosse(t, 960, 1000, 1050)), regard: lirePiste([[0, 0], [160, -3.5], [330, 3.5], [410, 0], [720, 3], [900, -3], [1100, 0]], t) }, pli = plier(c, m);
  const carte = place({ x: q.cx, y: q.cy, a: q.ca, autour: [100, 168] }), pd = carte(166, 172);
  grain(c, { m, entre: () => jambes(pli, [[[104.5, 203], [105, 233]], [[151, 203], [154, 233]]], [7.4, 7.2, 7.6]) });
  pieds(O.pieds, [[101, 235], [158, 235]]);
  ruban(pli(186, 138), [Math.max(pli(186, 138)[0], pd[0]) + 1, (pli(186, 138)[1] + pd[1]) / 2 + 8], pd, [5.6, 5.6, 5.6]);
  // la carte ondule : ses plis respirent quand il la bouge
  dans((x, y) => { const [u, v] = carte(x, y); return [u, v + Math.sin((x - 30) / 140 * Math.PI * 2) * .22 * q.ca]; }, () => {
    peindre('M29.5 118 L70 134 L99 128 L127 143 L166 130 L163 190 L158 202 L128 213 L98.5 204 L75 208 L62 200 L47 201 L38 172 Z', PAPIER);
    peindre([...O.carte.dehors, ...O.carte.dedans].join(' '));
    main(O.poingG); main(O.poingD);
  });
  const k = lirePiste([[0, 1], [130, 0], [385, 0], [480, 1.18], [600, .96], [720, 1]], t);
  if (k > .35) dans(place({ sx: k, a: (1 - k) * 24, autour: [208, 62] }), () => O.question.forEach((d) => peindre(d)));
}

// L'attente : le pied bat la mesure, puis un soupir (11-waiting).
const attenteP = poses([...CORPS5, 'j', 'tourne', 'leve'], [
  [0, 0, 0, 1, 0, 0, 0, 0, 0],
  [150, 0, 0, 1.008, 1, 0, 13, .03, -1],
  [300, 0, 0, .995, 0, 0, -9, .05, -1.5],
  [450, 0, 0, 1.01, 2, 1, 14, .1, -2.5],
  [600, 0, 0, 1.035, 4, 3, -7, .14, -4],
  [765, 0, 0, .945, -4, -6, 4, -.04, 3.5],
  [900, 0, 0, .95, -4, -5, 2, -.05, 3],
  [1100, 0, 0, 1.006, 0, 0, -3, 0, 0],
  [1260, 0, 0, 1, 0, 0, 0, 0, 0]]);
const attenteS = suite(attenteP, 1260);
function waiting(t: number) {
  const O = OBJETS.waiting, m = GRAINS.waiting, q = attenteP(t), c: Corps = { ...q, ...attenteS(t), clin: Math.max(bosse(t, 700, 775, 1010, 900), bosse(t, 200, 235, 280)), regard: lirePiste([[0, 0], [300, 1.5], [600, 3], [800, 0]], t) }, pli = plier(c, m);
  objet(O.malle);
  grain(c, { m });
  // la jambe croisée se balance depuis le genou : la cuisse ne bouge pas, le pied va le plus loin
  dans((x, y) => { const s = Math.min(1, Math.max(0, (y - 142) / 34)) * Math.min(1, Math.max(0, (112 - x) / 26)); return place({ a: q.j * s, autour: [96, 146] })(x, y); }, () => {
    peindre('M78 176 L84 155 L94 145 L108 142 L128 154 L120 164 L100 161 L90 176 L80 191 Z', PAPIER);
    peindre([...O.jambe.dehors, ...O.jambe.dedans].join(' '));
  });
  const g = porte(pli, 92, 128), d = porte(pli, 147, 130);
  dans(place({ x: g.x * .5, y: g.y * .5, a: g.x, autour: [92, 130] }), () => main(O.poingG));
  dans(place({ x: d.x, y: d.y }), () => { ruban([148, 146], [153, 152], [168.5, 150.5], [4, 6, 3]); main(O.poingD); });
  dans(place({ x: -q.j * .25, a: q.j * .5, autour: [96, 146] }), () => eclats(O.souffle, [60, 182], lirePiste([[0, 1], [90, .3], [160, 1.1], [300, .4], [450, 1.1], [620, .3], [700, 0], [1100, 0], [1210, 1]], t)));
}

// L'exploration : deux pas sur place, puis il reprend son élan (02-explore).
const TOUR = 1320, RECUL: Piste = [[0, 0], [.1, 6], [.5, 116], [.62, 104], [.82, 30], [1, 0]], LEVEE: Piste = [[0, 0], [.1, 12, 1], [.4, 12, 1], [.5, 3], [.66, -8], [.84, -6], [1, 0]], BASCULE: Piste = [[0, 0], [.1, -62, 1], [.36, -62, 1], [.5, -98], [.68, -72], [.86, -20], [1, 0]];
function walk(t: number) {
  const O = OBJETS.walk, m = GRAINS.walk, f = t / TOUR, W = Math.PI * 2;
  const fin = Math.min(1, t / 120, (TOUR - t) / 160), pas = Math.cos(f * 2 * W); // +1 quand les jambes sont ouvertes
  const c: Corps = { y: (1 - pas) * -4.4 * fin, h: 1 - .032 * Math.sin(f * 2 * W) * fin, penche: 3 * Math.sin(f * W) * fin, courbe: 2 * Math.sin(f * W) * fin, tourne: .1 * Math.sin(f * W), casquette: { y: Math.min(.4, -1.6 * Math.sin(f * 2 * W + .8) * fin), a: 1.8 * Math.sin(f * 2 * W + .6) * fin }, sac: { a: 1.4 * Math.sin(f * 2 * W + .9) * fin, h: 1 - .02 * Math.sin(f * 2 * W + .9) * fin }, clin: bosse(t, 600, 645, 700) }, pli = plier(c, m);
  // un pied : posé à l'avant, il recule au sol, se lève de l'arrière et repasse devant ; la hanche pivote avec lui, cachée par le corps
  const pied = (p: number) => { p = ((p % 1) + 1) % 1; return { hx: 98 + 30 * (1 - Math.cos(p * W)), x: lirePiste(RECUL, p), y: lirePiste(LEVEE, p), a: lirePiste(BASCULE, p) }; };
  sol(() => objet(O.sol));
  const g = pied(f), d = pied(f + .5), pg = place({ x: g.x, y: g.y, a: g.a, autour: [67, 216] }), pd = place({ x: d.x, y: d.y, a: d.a, autour: [67, 216] }), pose = fin < .34; // le dessin d'origine montre le pied arrière de profil
  grain(c, { m, entre: () => {
    for (const [k, p, o] of [[d, pose ? [182.5, 218] as P : pd(68, 214), () => (pose ? objet(O.piedD) : dans(pd, () => objet(O.piedG)))], [g, pg(68, 214), () => dans(pg, () => objet(O.piedG))]] as const) {
      const h = pli(k.hx, 194); ruban(h, genou(h, p, 41), p, [8.4, 7.8, 8.2]); o();
    }
  } });
  // les bras balancent à l'opposé des jambes : quand elles ont changé de côté, eux aussi
  const bras = (1 - Math.cos(f * W)) / 2, bas = Math.sin(f * W) ** 2;
  // chaque poing glisse le long du contour, à cheval sur le bord : il n'a pas de bras, il ne quitte donc jamais le corps
  const poing = (x: number, y: number, tour: number, o: string[]) => dans((u, v) => pli(...place({ a: tour, autour: [x, y] })(u, v)), () => main(o));
  poing(125, 128, -27 * bras - 5 * bas, O.poingG);
  poing(125, 128, -24 * bras + 5 * bas, O.poingD);
  eclats(O.eclats, [76, 82], lirePiste([[0, 1], [110, 0], [1180, 0], [1270, 1.12], [1320, 1]], t));
}
/** Le genou d'une jambe qui marche : toujours vers l'avant (la gauche). */
function genou(h: P, p: P, long: number): P { const x = p[0] - h[0], y = p[1] - h[1], l = Math.hypot(x, y) || 1, f = Math.sqrt(Math.max(0, long * long - l * l)) * .8; return [(h[0] + p[0]) / 2 - Math.abs(y) / l * f, (h[1] + p[1]) / 2 - Math.abs(x) / l * f * .3]; }

// La pause : il hume, boit une gorgée les yeux fermés, repose les épaules (05-coffee-break).
const pauseP = poses([...CORPS5, 'mx', 'my', 'ma', 'tourne', 'leve'], [
  [0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0],
  [220, 0, 0, .985, 3, 2, 5, 9, 5, .05, 2.5],
  [380, 0, 0, 1.012, 3, 2, 3, 3, -3, .06, 1.5],
  [636, 0, 1, 1, -9, -9, -3, 1, -24, -.08, -1],
  [820, 0, 1, .992, -11, -11, -3, 1, -28, -.1, -1],
  [1000, 0, 0, .965, 3, 2, 4, 6, 4, .05, 1],
  [1160, 0, 0, 1.006, 0, 0, 0, -1, -1, 0, 0],
  [1320, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0]]);
const pauseS = suite(pauseP, 1320, .8);
function sip(t: number) {
  const O = OBJETS.sip, m = GRAINS.sip, q = pauseP(t), c: Corps = { ...q, casquette: pauseS(t).casquette, clin: bosse(t, 470, 580, 1010, 900) }, pli = plier(c, m);
  objet(O.chaise);
  const colle = porte(pli, 184, 165).x; // le bord de la table reste contre lui quand il se recule
  dans((x, y) => [x + Math.min(0, colle) * borne((206 - x) / 16), y], () => objet(O.table));
  grain(c, { m });
  dans((x, y) => place({ a: 5 * bosse(t, 850, 1000, 1240) * Math.min(1, Math.max(0, (x - 128) / 24)), autour: [132, 168] })(x, y), () => {
    peindre('M100 180 L128 164 L137 172 L148 196 L140 200 L130 186 L104 188 Z', PAPIER); peindre([...O.jambe.dehors, ...O.jambe.dedans].join(' '));
  });
  const v = porte(pli, 146, 118), h = place({ x: v.x + q.mx, y: v.y + q.my, a: q.ma, autour: [150, 122] }), e = pli(93.5, 171.5), p = h(140, 129);
  ruban(e, [(e[0] + p[0]) / 2 + 3, (e[1] + p[1]) / 2 - 1 + q.my * .4], p, [3.4, 6, 6.6]);
  dans(h, () => { objet(O.tasse); peindre(O.poing[0]); peindre(O.pouce[0]); peindre(O.poing[1], PAPIER); peindre(O.pouce[1], PAPIER); });
  // la vapeur monte en ondulant ; elle s'efface quand la tasse penche
  const k = 1 - bosse(t, 430, 600, 1080, 940), T = h(168, 96);
  if (k > .5) dans((x, y) => { const u = (92 - y) / 50; return [T[0] - 168 + 186 + (x - 186) * (.4 + .6 * k) + 3.2 * Math.sin(u * 5 - t / 105) * Math.sin(Math.PI * t / 1320) * u, 92 - (92 - y) * k + (T[1] - 96) * .5]; }, () => O.vapeur.forEach((d) => peindre(d)));
}

// Le bonjour derrière le panneau : il se baisse, resurgit et secoue la main (12-welcome).
const coucouP = poses([...CORPS5, 'b', 'tourne'], [
  [0, 0, 0, 1, 0, 0, 0, 0],
  [170, -1, 15, .97, -3, -1, -16, -.05],
  [300, 2, -7, 1.02, 4, 2, 14, .08],
  [407, 2, -4, 1, 3, 2, 24, .05],
  [535, 1, -4, .995, 1, 1, -20, 0],
  [665, 2, -4, 1, 4, 2, 21, .05],
  [795, 1, -3, .995, 1, 1, -14, 0],
  [930, 0, -1, 1, 1, 0, 9, 0],
  [1150, 0, 0, 1, 0, 0, 0, 0]]);
const coucouS = suite(coucouP, 1150, .8);
function wave(t: number) {
  const O = OBJETS.wave, m = GRAINS.wave, q = coucouP(t), c: Corps = { ...q, casquette: coucouS(t).casquette, clin: Math.max(bosse(t, 120, 180, 270), bosse(t, 620, 665, 720)) }, pli = plier(c, m);
  const e = pli(169, 128), poignet = place({ x: e[0] - 169, y: e[1] - 128, a: q.b, autour: [169, 128] }), p = poignet(181.5, 100);
  ruban(e, [(e[0] + p[0]) / 2 + 4.5, (e[1] + p[1]) / 2 + 3], p, [6.4, 6.4, 6.4]);
  grain(c, { m });
  dans(poignet, () => dans(place({ a: q.b * .45, autour: [182, 98] }), () => main(O.main)));
  objet(O.panneau); main(O.doigts);
  dans(place({ x: e[0] - 169, y: e[1] - 128, a: q.b * .4, autour: [169, 128] }), () => eclats(O.eclats, [186, 82], lirePiste([[0, 1], [100, 0], [290, 0], [400, 1.16], [520, .96], [660, 1.1], [860, 1]], t)));
}

// Comme d'hab : il hume sa tasse, boit une gorgée les yeux fermés, et le cœur ressort de la tasse (18-latte).
const latteP = poses([...CORPS5, 'mx', 'my', 'ma', 'tourne', 'leve', 'pied'], [
  [0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0],
  [170, 0, 0, .982, -5, -4, -2, 5, -3, -.06, 1.6, -5],
  [330, 0, 0, 1.012, -3, -2, 10, -17, 6, -.05, 0, 3],
  [470, 0, 0, 1.024, 7, 8, 17, -22, 17, .03, -3.4, 9],
  [640, 0, 0, 1.02, 8, 9, 18, -23, 20, .04, -3.8, 7],
  ['820!', 0, 0, .966, -3, -3, -2, 5, -3, -.03, .8, -9],
  [930, 0, 0, 1.012, 1, 1, 1, -2, 1.5, 0, -.4, 4],
  [1050, 0, 0, .997, 0, 0, 0, .4, -.4, 0, 0, -1.2],
  [1200, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0]]);
const latteS = suite(latteP, 1200, .8);
function latte(t: number) {
  const O = OBJETS.latte, m = GRAINS.latte, q = latteP(t), c: Corps = { ...q, ...latteS(t), clin: bosse(t, 380, 470, 830, 720) }, pli = plier(c, m);
  objet(O.tabouret); objet(O.appui);
  dans(place({ a: q.pied, autour: [88, 180] }), () => objet(O.jambe));
  grain(c, { m });
  const v = porte(pli, 92, 135), h = place({ x: v.x + q.mx, y: v.y + q.my, a: q.ma, autour: [80, 136] }), e = pli(187, 143), p = h(131, 156);
  ruban(e, [(e[0] + p[0]) / 2 + 3, Math.max(e[1], p[1]) + 20 + q.my * .3], p, [3.6, 7, 6.4]);
  dans(h, () => { peindre('M44 120 L52 110 L78 106 L100 109 L113 119 L112 140 L100 160 L80 167 L60 162 L46 140 Z', PAPIER); objet(O.tasse); main(O.poingG); main(O.poingD); });
  // le cœur s'efface à la gorgée, puis monte de la tasse et se pose
  const k = lirePiste([[0, 1], [90, 1.08], [230, 0], [800, 0], [960, 1.14], [1080, .97], [1200, 1]], t), l = lirePiste([[0, 0], [230, -10], [231, 46], [800, 46], [980, -4], [1100, 1], [1200, 0]], t);
  if (k > .08) dans(place({ x: l * .5, y: l, a: 9 * Math.sin(t / 95) * bosse(t, 800, 900, 1180), sx: k, autour: [50, 96] }), () => O.coeur.forEach((d) => peindre(d)));
}

// La une collée (17-lookout, mains et poses du tour 4) : la main en visière, il guette la photo, la prend par le bord, cède sous son poids, la presse à plat, la lisse jusqu'au coin, la lâche, s'accroupit et saute derrière.
// Un seul personnage, d'un bloc : il est devant la photo tant qu'il y touche, et ne passe derrière (`PASSE`) qu'une fois accroupi, quand plus rien de lui ne la croise.
/** Le bas de la photo dans le dessin ; son bord, quand il la colle par le côté. `PASSE` : l'instant où il passe derrière. `SAUTE` : il quitte le sol. */
export const BORD = 52, COTE = 30, PASSE = 1196, SAUTE = 1206;
/** Ce que fait la photo dans ses mains, en unités du dessin : il la reçoit un peu haut, elle descend à sa place en le faisant ployer, et n'en bouge plus. Il ne la remonte jamais : il la presse. */
export const PORTE: Piste = [[560, -34], [690, 0]];
/** Il tient le bord de `PREND` à `LACHE` : le pouce devant, les doigts derrière. Avant `GUETTE`, c'est le dessin 17. */
const GUETTE = 330, PREND = 560, LACHE = 734;
/** Tous les jours : le même geste, un seul balayage, d'autant plus court. */
export const ABREGE = 190;
const JOUR: Piste = [[820, 820], [858, 931], [881, 1000], [915, 1102], [965, 1155], [PASSE - ABREGE, PASSE], [1380 - ABREGE, 1380]];
/** L'instant du geste entier, pour un instant du geste de tous les jours. */
const auJour = (t: number) => (t <= 820 ? t : t >= PASSE - ABREGE ? t + ABREGE : lirePiste(JOUR, t));
const COLLE = [...CORPS5, 'tourne', 'leve', 'regard', 'clin', 'p', 'repli'] as const;
type Ligne = Parameters<typeof poses>[1][number];
const COLLE_FACE: Ligne[] = [
  [0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0],
  [170, 0, 1, .975, 5, 3, .04, -1, 0, 0, 0, 0],
  [GUETTE, 0, 0, 1.02, -4, -3, 0, -4, 0, 0, 0, 0],
  [380, 0, 2, .97, 0, -3, .15, -4, 0, 0, 0, 0],
  [430, 0, 1, .97, 1, 1, .24, -3, 0, 0, 0, 0],
  [515, 0, -1, 1.04, -3, 0, 0, -6, 0, 0, 0, 0],
  [PREND, 0, 0, 1.025, -3, 0, 0, -6, 0, 0, 0, 0],
  [635, 0, 6, .913, 2, 1, .02, -3, 0, .2, 0, 0],
  [685, 1, 10, .859, 3, 2, 0, -2, 0, 1, 0, 0],
  [722, 1, 10, .85, 5, 4, 0, -2, 0, .8, 0, 0],
  [775, -1, 4, .93, -8, -6, -.21, -4, -1, 0, 0, 0],
  [855, -1, 4, .925, -9, -7, -.2, -4, -1, 0, 0, 0],
  [930, 0, 1, .965, 2, 2, .85, -3, 2, 0, 0, 0],
  [1035, 0, 3, .956, 9, 7, 2.3, -4, 5, 0, 0, 0],
  [1090, 3, 1, .97, 10, 5, 1.2, -3, 3, 0, 0, 0],
  [1130, 1, 2, .975, 2, 0, .4, -1, 1, 0, 0, 0],
  [PASSE, 0, 10, .808, -1, -1, 0, 1, 0, 1, 0, 0],
  [1258, 0, -38, 1.11, 0, 0, 0, -4, 0, 0, -14, .1],
  [1318, 0, -122, 1.04, 0, 0, .1, -4, 0, 0, -124, .8],
  [1380, 0, -184, .9, 0, 0, .1, -4, 0, 0, -188, 1]];
const COLLE_COTE: Ligne[] = [
  [0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0],
  [170, 1, 1, .975, 7, 3, .04, -1, 0, 0, 0, 0],
  [GUETTE, 0, 0, 1.02, -3, -2, -.1, -3, 0, 0, 0, 0],
  [380, 0, 1, .98, 1, 0, -.12, -4, -1, 0, 0, 0],
  [445, 2, 2, .956, -3, -1, -.15, -3, -1, 0, 0, 0],
  [520, -1, -1, 1.026, -3, -3, -.25, -3, -1, 0, 0, 0],
  [PREND, -1, 0, 1.02, -6, -4, -.23, -3, -1, 0, 0, 0],
  [628, 2, 5, .93, -4, 1, -.24, -3, -1, .1, 0, 0],
  [685, 2, 9, .88, 2, 3, -.2, 0, -1, 1, 0, 0],
  [720, 4, 9, .86, 8, 7, -.2, 0, -1, .9, 0, 0],
  [775, 5, 4, .93, -21, -9, -.4, -1, -2, 0, 0, 0],
  [860, 5, 3, .94, -21, -9, -.4, -1, -2, 0, 0, 0],
  [930, 6, 2, .955, -16, -7, -.4, -3, -2, 0, 0, 0],
  [1045, 5, 2, .92, -18, -9, -.45, -4, -2, 0, 0, 0],
  [1100, 0, 1, .98, -10, -3, -.2, -2, -1, 0, 0, 0],
  [1140, 4, 2, .95, 6, 1, -.17, -2, -1, 0, 0, 0],
  [PASSE, 0, 9, .815, 4, 2, -.1, -3, -1, 1, 0, 0],
  [1258, -34, -30, 1.09, -14, -8, -.44, -3, -2, 0, -16, .1],
  [1318, -128, -66, 1.03, -10, -5, -.5, -4, -2, 0, -70, .8],
  [1380, -226, -74, .96, -4, -2, -.4, -3, -2, 0, -82, 1]];
// Ses poignets et leur angle, ses coudes, à leur place dans le dessin. En l'air, ils suivent le corps.
const BRAS = ['gx', 'gy', 'ga', 'dx', 'dy', 'da', 'kgx', 'kgy', 'kdx', 'kdy'] as const;
const BRAS_FACE: Ligne[] = [
  [GUETTE, 59, 68, 76, 199, 148, -35, 19, 88, 209, 127],
  [378, 44, 74, 40, 216, 133, 2, 12, 101, 214, 152],
  [430, 35, 90, 4, 223, 99, 15, 28, 139, 220, 147],
  [510, 48, 37, -1, 205, 36, 3, 44, 80, 209, 85],
  [PREND, 48, 27, 0, 205, 27, 0, 45, 75, 209, 72],
  [690, 47, 61, 0, 204, 61, 0, 43, 111, 214, 112],
  [722, 47, 61, 0, 204, 61, 0, 46, 119, 215, 112],
  [743, 48, 60, 0, 205, 60, 1, 45, 112, 216, 114],
  [784, 45, 54, -8, 207, 54, 9, 38, 86, 215, 88],
  [861, 45, 54, -8, 207, 54, 9, 38, 86, 215, 88],
  [940, 32, 55, -12, 219, 54, 12, 43, 98, 216, 99],
  [1045, 28, 56, -10, 229, 57, 10, 45, 98, 224, 95],
  [1082, 29, 67, -8, 226, 65, 10, 42, 110, 220, 111],
  [1118, 35, 92, -19, 220, 95, 21, 33, 144, 227, 137],
  [1160, 38, 139, -40, 223, 138, 39, 46, 179, 211, 183],
  [PASSE, 39, 148, -51, 229, 125, 18, 58, 187, 209, 178],
  [1258, 35, 94, -47, 226, 82, 31, 60, 117, 222, 110],
  [1318, 39, -7, -32, 226, -18, 36, 62, 20, 208, 13],
  [1380, 46, -79, -18, 215, -83, 23, 47, -39, 223, -44]];
const BRAS_COTE: Ligne[] = [
  [GUETTE, 59, 68, 76, 199, 148, -35, 19, 88, 209, 127],
  [378, 50, 82, 28, 219, 146, 5, 17, 100, 210, 157],
  [430, 49, 102, -35, 131, 143, -45, 37, 132, 149, 150],
  [475, 53, 85, -57, 62, 143, -72, 30, 119, 107, 185],
  [550, 40, 64, -89, 40, 124, -90, 57, 79, 79, 167],
  [PREND, 39, 64, -90, 39, 124, -90, 56, 85, 79, 166],
  [690, 39, 98, -90, 39, 158, -90, 46, 110, 94, 186],
  [722, 39, 98, -90, 39, 158, -90, 48, 113, 96, 184],
  [743, 44, 98, -90, 44, 158, -90, 49, 115, 93, 181],
  [780, 38, 97, -79, 38, 157, -98, 59, 113, 84, 183],
  [860, 38, 97, -79, 38, 157, -98, 59, 118, 84, 179],
  [942, 38, 84, -84, 38, 170, -96, 45, 108, 94, 188],
  [1045, 38, 70, -75, 38, 182, -102, 50, 100, 89, 181],
  [1085, 50, 82, -69, 50, 177, -103, 48, 111, 98, 183],
  [1122, 64, 126, -56, 71, 180, -90, 57, 144, 133, 189],
  [1165, 183, 120, 10, 187, 187, 77, 83, 166, 175, 197],
  [PASSE, 224, 91, 43, 222, 193, 111, 187, 86, 183, 204],
  [1258, 185, 45, 56, 188, 128, 105, 141, 54, 139, 142],
  [1318, 92, 19, 53, 90, 94, 108, 49, 30, 36, 107],
  [1380, -30, 26, 52, -30, 91, 103, -76, 65, -81, 100]];
/** Ses mains ouvertes : 0, à plat, les doigts écartés ; 1, refermées. */
const FERME: Piste = [[GUETTE, .35], [382, .6], [435, .04], [513, .2], [550, .84], [PREND, 1], [728, 1], [LACHE, .9], [752, .48], [775, 0], [1060, 0], [1114, .75], [1160, .87], [PASSE, 1], [1260, .69], [1320, .35], [1380, .4]];
// Les gants du tour 4, le poignet à l'origine. À plat, de profil et refermés : les mêmes points dans le même ordre, on passe de l'un à l'autre.
const PLAT = ['M-6 2 C-16 -2 -17 -11 -21 -19 C-24 -26 -18 -30 -13 -25 C-17 -36 -8 -40 -4 -32 C-4 -43 7 -43 7 -32 C11 -40 19 -35 16 -26 L14 -19 C20 -25 28 -19 22 -12 C16 -5 14 1 5 3 C2 4 -3 4 -6 2 Z', 'M-4 -2 C-12 -6 -12 -13 -17 -21 C-18 -24 -15 -23 -12 -18 C-10 -14 -8 -15 -9 -19 L-11 -29 C-11 -33 -8 -32 -7 -28 L-4 -19 C-3 -17 -1 -17 -1 -20 L0 -33 C0 -37 3 -37 3 -33 L3 -20 C3 -17 5 -17 6 -19 L10 -29 C12 -33 14 -31 12 -26 L9 -15 C8 -10 10 -10 14 -14 C18 -18 21 -18 18 -14 C12 -7 11 -3 4 -2 C1 -1 -1 -1 -4 -2 Z'] as const;
const ETROIT = ['M-6 2 C-13 -2 -14 -12 -14 -19 C-15 -25 -13 -28 -10 -28 C-10 -35 -6 -38 -3 -36 C-1 -42 8 -41 8 -34 C14 -33 14 -29 12 -23 L11 -17 C16 -23 23 -18 18 -11 C14 -5 12 1 5 3 C1 4 -3 4 -6 2 Z', 'M-4 -2 C-9 -6 -10 -13 -10 -19 C-10 -23 -9 -23 -8 -19 C-7 -16 -6 -17 -6 -20 L-6 -30 C-6 -33 -4 -33 -4 -30 L-3 -21 C-2 -18 -1 -18 -1 -21 L0 -33 C0 -37 3 -37 3 -33 L3 -22 C3 -19 5 -19 5 -22 L7 -27 C8 -31 10 -29 9 -25 L6 -14 C5 -10 8 -9 10 -12 C14 -17 17 -16 14 -12 C10 -6 10 -3 3 -2 C1 -1 -1 -1 -4 -2 Z'] as const;
const REFERME = ['M-7 2 C-16 -1 -19 -10 -17 -18 C-15 -24 -11 -25 -8 -24 C-6 -29 -2 -29 1 -27 C7 -30 11 -26 11 -23 C16 -23 20 -17 14 -11 L12 -10 C19 -13 21 -7 17 -3 C11 2 9 3 5 4 C-1 5 -4 4 -7 2 Z', 'M-5 -2 C-12 -5 -14 -10 -12 -16 C-11 -20 -10 -20 -10 -16 C-9 -12 -8 -12 -7 -15 L-5 -20 C-4 -24 -2 -24 -3 -20 L-4 -17 C-4 -14 -2 -13 -1 -16 L2 -21 C5 -25 7 -23 5 -20 L2 -15 C1 -13 3 -12 5 -14 L9 -18 C12 -20 14 -18 11 -15 L7 -12 C4 -13 -1 -11 -2 -7 C1 -8 3 -10 8 -7 C11 -6 15 -9 12 -6 C9 -3 8 -2 4 -1 C1 0 -2 -1 -5 -2 Z'] as const;
/** Le pouce qui tient le bord, l'origine sur ce bord. Ses quatre doigts sont derrière la photo, qui les cache : ils ne sont pas dessinés. */
const POUCE = ['M-18 0 C-11 0 -7 1 -4 -2 C-3 -9 -6 -15 2 -17 C10 -19 14 -12 14 -2 C14 5 11 12 6 14 C-3 19 -15 14 -18 0 Z', 'M-12 3 C-5 4 0 2 0 -4 C0 -8 -1 -13 4 -13 C9 -13 11 -3 8 5 C5 12 -6 14 -12 3 Z', 'M-5 8 C-3 4 1 3 4 5 C1 5 -1 7 -5 8 Z'] as const;
const gant = (ferme: number, profil: boolean) => { const [d, j] = profil ? ETROIT : PLAT; peindre(mele(d, REFERME[0], ferme)); peindre(mele(j, REFERME[1], ferme), PAPIER); };
const joue = (corps: Ligne[], bras: Ligne[], jour: boolean) => {
  const q = poses(COLLE, corps), b = poses(BRAS, bras), a = (t: number) => (jour ? auJour(t) : t), amorti = (t: number) => { const c = q(a(t)); return { ...c, x: c.x * .25, y: c.y * .25 }; };
  return { a, q, b, s: suite(amorti, jour ? 1380 - ABREGE : 1380, .8) };
};
const COLLER = { face: joue(COLLE_FACE, BRAS_FACE, false), cote: joue(COLLE_COTE, BRAS_COTE, false), faceJour: joue(COLLE_FACE, BRAS_FACE, true), coteJour: joue(COLLE_COTE, BRAS_COTE, true) };
// Sans le poing sur la hanche, on voit le flanc du sac.
const LIBRE: Modele = { ...GRAINS.lookout, sac: [...GRAINS.lookout.sac, 'M200.5 128.5 C208 137 212 147 212 156 C212 168 204 179 192 182.5 L183 184 L179 180 L193 136 Z'] };
/** Une main, autour de son poignet : `ici` dans le dessin d'origine, `la` maintenant. */
const auPoignet = (f: () => void, ici: P, la: P, a: number) => dans(place({ x: la[0] - ici[0], y: la[1] - ici[1], a, autour: ici }), f);
/** De côté, ses bras changent d'épaule : le second passe derrière lui pour coller, puis devant ; le premier part derrière pour prendre l'élan. */
const DERRIERE = 395, ELAN = 1110, DEVANT = 1140;
function coller(ici: number, cote = false, jour = false) {
  const O = OBJETS.lookout, F = OBJETS.celebrate, J = COLLER[cote ? (jour ? 'coteJour' : 'cote') : jour ? 'faceJour' : 'face'], t = J.a(ici), q = J.q(t), b = J.b(t);
  const guette = t < GUETTE, m = guette ? GRAINS.lookout : LIBRE; // la main sur la visière et le poing sur la hanche suivent le corps, puis partent
  const c: Corps = { ...q, ...J.s(ici), clin: Math.max(q.clin, bosse(t, 120, 165, 225)) }, pli = plier(c, m), pince = t >= PREND && t < LACHE, bord = (cote ? COTE : BORD + lirePiste(PORTE, t));
  const bras = (gauche: boolean) => {
    const sens = gauche ? 1 : -1, a = gauche ? b.ga : b.da, epaule = gauche ? (cote && t >= ELAN ? pli(87, 129) : pli(70.5, 124)) : cote ? pli(t < DERRIERE ? 193 : t < DEVANT ? 119 : 167, 141) : pli(196, 125);
    let w: P = gauche ? [b.gx, b.gy] : [b.dx, b.dy]; const tient: P = cote ? [bord, w[1]] : [w[0], bord];
    if (pince) w = cote ? [bord + 9, w[1] - 1.5 * sens] : [w[0], bord + 9];
    ruban(epaule, gauche ? [b.kgx, b.kgy] : [b.kdx, b.kdy], w, [7.2, 6, 6.8]);
    if (pince) { dans(place({ x: tient[0], y: tient[1], a, sx: sens * .98, sy: .98 }), () => { piece(POUCE[0], POUCE[1]); peindre(POUCE[2]); }); return; }
    const e = cote ? .86 : .89;
    dans(place({ x: w[0], y: w[1], a, sx: sens * e, sy: e }), () => gant(Math.min(1, lirePiste(FERME, t) + (!gauche && t < 430 ? .32 * borne((430 - t) / 50) : 0)), cote));
  };
  const vol = borne(-q.p / 34), air = t >= SAUTE && vole, elan = cote && t >= ELAN, sousLui = cote && t >= DERRIERE && t < DEVANT;
  if (elan) bras(true);
  grain(c, { m, entre: () => {
    const g = pli(95, 194), d = pli(165, 193), z = 1.6 * (g[1] - 194);
    if (sousLui) bras(false);
    if (air) { // les jambes finissent de pousser, puis se replient
      const x = cote ? q.x * .82 : 0, f: P = [97 + x + 4 * vol, 234 + q.p - 20 * q.repli], h: P = [182 + x - 14 * vol, 232 + q.p - 26 * q.repli];
      membre(g, f, 45, 1, [8, 7.4, 8.6]); membre(d, h, 45, -1, [8, 7.4, 8.6]);
      dans(place({ x: f[0] - 90, y: f[1] - 213, a: 18 * vol, autour: [90, 214] }), () => objet(F.piedG)); dans(place({ x: h[0] - 152, y: h[1] - 213, a: -18 * vol, autour: [152, 214] }), () => objet(F.piedD)); // ses vraies chaussures (22-celebrate)
    } else { ruban(g, [68 + g[0] - 95 - z, 213], [97, 234], [8, 7.4, 8.6]); membre(d, [188, 232], 46, -1, [8.6, 8.4, 9.2]); }
  } });
  if (!air) pieds(O.pieds, [[94, 235], [185, 234]]);
  if (guette) { // il part du dessin 17, au trait près
    const V: P = [63, 72], H: P = [199, 148], vg = porte(pli, 100, 62), vd = porte(pli, 190, 155), g: P = [V[0] + vg.x, V[1] + vg.y], d: P = [H[0] + vd.x, H[1] + vd.y];
    ruban(pli(69.5, 122), [15 + vg.x * .6, 92 + vg.y * .6], g, [7, 6.2, 6.4]); auPoignet(() => main(O.paume), V, g, 0);
    ruban(pli(196.5, 128), pli(202, 140), d, [6, 6, 6]); auPoignet(() => main(O.poing), H, d, 0);
  } else { if (!elan) bras(true); if (!sousLui) bras(false); }
  eclats(O.eclats, [70, 78], lirePiste([[0, 1], [110, 0]], t));
}
/** Les instants où son dessin change d'un coup : l'app n'interpole pas par-dessus. */
const coupes = (cote: boolean, jour: boolean) => [GUETTE, ...(cote ? [DERRIERE, ELAN, DEVANT] : []), PREND, LACHE].map((v) => { if (!jour || v <= 820) return v; let a = 820, z = 1380 - ABREGE; for (let i = 0; i < 40; i++) { const k = (a + z) / 2; if (auJour(k) < v) a = k; else z = k; } return Math.ceil(z * 100) / 100; }).sort((a, z) => a - z);

const geste = (nom: string, duree: number, accent: number, f: (t: number) => void): Geste => ({ nom, duree, accent, image: (t, enLAir = false) => { vole = enLAir; try { return dessiner(() => f(Math.min(duree, Math.max(0, t)))); } finally { vole = false; } } });
export const GESTES = {
  photo: geste('Le photographe', 1125, 660, photo),
  stamp: geste('Le coup de tampon', 1040, CONTACT, tampon),
  lookout: geste('La main au front', 1050, 395, lookout),
  'hat-tip': geste('Le salut', 1050, 509, hatTip),
  wave: geste('Le bonjour', 1150, 407, wave),
  celebrate: geste('Le saut', 1070, 334, celebrate),
  orient: geste('La carte', 1190, 410, orient),
  waiting: geste('L’attente', 1260, 765, waiting),
  walk: geste('La marche', TOUR, 330, walk),
  sip: geste('La gorgée', 1320, 636, sip),
  latte: geste('Comme d’hab', 1200, 820, latte),
  paste: { ...geste('La une collée', 1380, 760, (t) => coller(t)), coupes: coupes(false, false) },
  'paste-side': { ...geste('La une collée, par le côté', 1380, 760, (t) => coller(t, true)), coupes: coupes(true, false) },
  'paste-day': { ...geste('La une collée, tous les jours', 1380 - ABREGE, 760, (t) => coller(t, false, true)), coupes: coupes(false, true) },
  'paste-side-day': { ...geste('La une collée par le côté, tous les jours', 1380 - ABREGE, 760, (t) => coller(t, true, true)), coupes: coupes(true, true) },
} satisfies Record<string, Geste>;
export type NomGeste = keyof typeof GESTES;
