// Fabrique fixtures/intro-places.json : ce que l'introduction du site (src/scripts/intro-scene.ts) dessine à chaque instant.
//   npx tsx mobile/ios/tests/intro-places.ts   (depuis la racine du dépôt ; à refaire si poses.json ou intro-scene.ts change)
// Tout vient du vrai code : ses toiles sont fausses, et notent où chaque pièce est posée au lieu de peindre.
import { readFileSync, writeFileSync } from 'node:fs';
import { creer } from '../../../src/scripts/intro-scene';
import { GESTES } from '../../../src/scripts/grain/gestes';
const lire = (f: string) => JSON.parse(readFileSync(f, 'utf8')), P = lire('public/motion/intro/poses.json'), logo = lire('public/motion/intro/logo.json'), D = 3;
type M = [number, number, number, number, number, number];
const fois = (m: M, n: M): M => [m[0] * n[0] + m[2] * n[1], m[1] * n[0] + m[3] * n[1], m[0] * n[2] + m[2] * n[3], m[1] * n[2] + m[3] * n[3], m[0] * n[4] + m[2] * n[5] + m[4], m[1] * n[4] + m[3] * n[5] + m[5]];
const point = (m: M, x: number, y: number) => [(m[0] * x + m[2] * y + m[4]) / D, (m[1] * x + m[3] * y + m[5]) / D];
const trois = (m: M) => [[0, 0], [100, 0], [0, 100]].flatMap(([x, y]) => point(m, x, y));
let toiles: any[] = [], o: any = null, peint: any = null;
function fausseToile() {
  const toile: any = { n: toiles.length }; toiles.push(toile);
  let m: M = [1, 0, 0, 1, 0, 0], trait: number[][] = []; const pile: any[] = [], e: any = { shadowOffsetY: 0, fillStyle: '' }, vue = toile.n === 0;
  const actes: any = {
    save: () => pile.push([m, { ...e }]), restore: () => { const [a, b] = pile.pop(); m = a; Object.assign(e, b); }, setTransform: (...a: M) => { m = a; },
    translate: (x: number, y: number) => { m = fois(m, [1, 0, 0, 1, x, y]); }, scale: (x: number, y: number) => { m = fois(m, [x, 0, 0, y, 0, 0]); }, rotate: (a: number) => { m = fois(m, [Math.cos(a), Math.sin(a), -Math.sin(a), Math.cos(a), 0, 0]); },
    beginPath: () => { trait = []; }, lineTo: (x: number, y: number) => { trait.push([x, y]); },
    clip: () => { if (vue && o && trait.length) o.contour = trait.flat(); }, rect: (x: number, y: number) => { if (vue && o) o.fente = trois(fois(m, [1, 0, 0, 1, 0, y])); },
    fill: () => { if (!vue || !o) return; if (e.fillStyle === P.couleurs.crema) o.haut = [trait[2][1]]; else if (e.fillStyle === P.couleurs.clair && trait.length === 3) o.coin = trait.flat(); },
    drawImage: (image: any, x: number, y: number) => {
      if (!vue || !o) return;
      if (peint && image === peint.toile) { grain(peint, x, y, e.shadowOffsetY / D / P.ombre.y); return; }
      const nom = NOMS[image.n]; if (nom) o[nom] = trois(nom === 'feuille' ? m : fois(m, [1, 0, 0, 1, x + 40, nom === 'sol' ? y + 40 : 0]));
    },
  };
  const c = new Proxy(e, { get: (q, k: string) => k === 'matrice' ? m : k === 'toile' ? toile : actes[k] ?? (k in q ? q[k] : () => {}), set: (q, k: string, x) => ((q[k] = x), true) });
  toile.getContext = () => c; return toile;
}
/** L'ordre où le site fabrique ses toiles : la vue, le sol, chaque bande et son ombre, l'atelier du grain, la feuille. */
const NOMS: Record<number, string> = { 1: 'sol', 2: 'bande1', 4: 'bande2', 7: 'feuille' };
const grain = ({ nom, t, vole, m }: any, dx: number, dy: number, ombre: number) => { if (!o) { peint = null; return; } o.grain = [[128, 240], [128, 0], [256, 240]].flatMap(([x, y]) => point(m, x, y)).map((z, i) => z + (i % 2 ? dy : dx)).concat(ombre); o.dessin = [nom, t, vole, !('feuille' in o), !('haut' in o)]; peint = null; };
Object.assign(globalThis, { document: { createElement: fausseToile }, Path2D: class {}, devicePixelRatio: D });
function relever(donnees: any, premiere: boolean) {
  toiles = []; o = null; peint = null;
  const moteur: any = { GESTE: GESTES, image: (nom: string, t: number, vole = false) => ({ nom, t, vole }), surToile: (c: any, i: any) => { peint = { ...i, m: c.matrice, toile: c.toile }; if (c.toile.n === 0) grain(peint, 0, 0, 0); } };
  const J = premiere ? P.premiere : P.quotidienne, s = creer({ appendChild() {} } as any, P, logo, { largeur: donnees.largeur, hauteur: donnees.hauteur, photo: { ...donnees.photo, bord: 0, focal: [0.5, 0.5] }, grain: donnees.grain } as any, moteur, { premiere, geste: donnees.geste, densite: D, haut: donnees.haut });
  s.imprimer(null);
  return (ms: number, sortie = 0) => {
    o = null; s.dessiner(ms); o = { ms, sortie };
    if (sortie) s.quitter(sortie * P.temps.quitter); else s.dessiner(ms);
    o.eclats = null; if (!sortie) for (const [q, z] of J.eclats) if (q <= ms + 1) o.eclats = z;
    return o;
  };
}
const etats = [
  { geste: 'photo', largeur: 390, hauteur: 844, haut: 47, photo: { cx: 195, cy: 391, w: 362, h: 350, angle: -1.5 }, grain: { x: 232, y: 470, taille: 152 } },
  { geste: 'celebrate', largeur: 390, hauteur: 844, haut: 47, photo: { cx: 195, cy: 466, w: 362, h: 290, angle: -1 }, grain: { x: 260, y: 185, taille: 118 } },
  { geste: 'latte', largeur: 320, hauteur: 568, haut: 20, photo: { cx: 160, cy: 280, w: 292, h: 160, angle: -1.5 }, grain: { x: 200, y: 80, taille: 112 } },
  { geste: 'orient', largeur: 430, hauteur: 932, haut: 59, photo: { cx: 215, cy: 480, w: 330, h: 400, angle: -2 }, grain: { x: 318.4, y: 120.7, taille: 96 } }];
const cas = etats.flatMap((donnees) => [false, true].map((premiere) => { const f = relever(donnees, premiere), J = premiere ? P.premiere : P.quotidienne, images: any[] = [];
  for (let ms = 0; ms < J.duree; ms += 10) images.push(f(ms));
  images.push(f(J.duree - 5)); // à la toute fin, le site a déjà rendu la page
  for (const ms of [0.1, 0.3, 0.5, 0.58, 0.65, 0.75, 0.9]) for (const s of [0.1, 0.3, 0.6, 0.95]) images.push(f(Math.round(ms * J.duree), s));
  return { donnees, premiere, images }; }));
writeFileSync('mobile/ios/tests/fixtures/intro-places.json', JSON.stringify({ gestes: Object.fromEntries(Object.entries(GESTES).map(([k, g]: any) => [k, g.duree])), cas }, (_, x) => (typeof x === 'number' ? Math.round(x * 1000) / 1000 : x)));
console.log(cas.reduce((n, c) => n + c.images.length, 0), 'images');
