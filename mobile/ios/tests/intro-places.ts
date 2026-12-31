// Fabrique fixtures/intro-places.json : ce que l'introduction du site (src/scripts/intro-scene.ts) pose à chaque instant.
//   npx tsx mobile/ios/tests/intro-places.ts   (depuis la racine du dépôt ; à refaire si poses.json ou intro-scene.ts change)
import { readFileSync, writeFileSync } from 'node:fs';
import { courbe, creer, places, pose, somme } from '../../../src/scripts/intro-scene';
const poses = JSON.parse(readFileSync('public/motion/intro/poses.json', 'utf8')), logo = JSON.parse(readFileSync('public/motion/intro/logo.json', 'utf8')), DENSITE = 3;
const entre = (l: [number, number][], t: number) => { if (t <= l[0][0]) return l[0][1]; for (let i = 1; i < l.length; i++) if (t < l[i][0]) { const [a, b] = [l[i - 1], l[i]]; return a[1] + ((b[1] - a[1]) * (t - a[0])) / (b[0] - a[0]); } return l[l.length - 1][1]; };
const mesure = (d: any) => ({ largeur: d.largeur, hauteur: d.hauteur, photo: { ...d.photo, bord: 0, focal: [0.5, 0.5] as [number, number] }, grain: d.grain });

// Le grain vient du vrai code : ses toiles sont fausses, et notent où il est dessiné au lieu de peindre.
type M = [number, number, number, number, number, number];
const fois = (m: M, n: M): M => [m[0] * n[0] + m[2] * n[1], m[1] * n[0] + m[3] * n[1], m[0] * n[2] + m[2] * n[3], m[1] * n[2] + m[3] * n[3], m[0] * n[4] + m[2] * n[5] + m[4], m[1] * n[4] + m[3] * n[5] + m[5]];
let peint: { nom: string; t: number; m: M; toile: any } | null = null, vu: { nom: string; t: number; points: number[] } | null = null;
const point = (m: M, x: number, y: number) => [(m[0] * x + m[2] * y + m[4]) / DENSITE, (m[1] * x + m[3] * y + m[5]) / DENSITE];
const noter = (dx: number, dy: number, ombre: number) => { const { nom, t, m } = peint!; vu = { nom, t, points: [...point(m, 128, 240), ...point(m, 128, 0), ...point(m, 256, 240)].map((z, i) => z + (i % 2 ? dy : dx)).concat(ombre) }; peint = null; };
function fausseToile() {
  const toile: any = {}; let m: M = [1, 0, 0, 1, 0, 0]; const pile: [M, number][] = [], etat: any = { shadowOffsetY: 0 };
  const actes: any = {
    save: () => pile.push([m, etat.shadowOffsetY]), restore: () => { [m, etat.shadowOffsetY] = pile.pop()!; }, setTransform: (...a: M) => { m = a; },
    translate: (x: number, y: number) => { m = fois(m, [1, 0, 0, 1, x, y]); }, scale: (x: number, y: number) => { m = fois(m, [x, 0, 0, y, 0, 0]); }, rotate: (a: number) => { m = fois(m, [Math.cos(a), Math.sin(a), -Math.sin(a), Math.cos(a), 0, 0]); },
    drawImage: (image: any, x: number, y: number) => { if (peint && image === peint.toile) noter(x, y, etat.shadowOffsetY / DENSITE / poses.ombre.y); },
  };
  const c = new Proxy(etat, { get: (e, k: string) => k === 'matrice' ? m : k === 'toile' ? toile : actes[k] ?? (k in e ? e[k] : () => {}), set: (e, k: string, x) => ((e[k] = x), true) });
  toile.getContext = () => c; return toile;
}
Object.assign(globalThis, { document: { createElement: fausseToile }, Path2D: class {}, devicePixelRatio: DENSITE });
function acteur(P: any, donnees: any, premiere: boolean) {
  const moteur: any = { image: (nom: string, t: number) => ({ nom, t }), surToile: (c: any, i: any) => { peint = { ...i, m: c.matrice, toile: c.toile }; if (i.t === fin) noter(0, 0, 0); } };
  const l = P.gestes[donnees.geste].temps, fin = l[l.length - 1][1];
  const s = creer({ appendChild() {} } as any, P, logo, mesure(donnees) as any, moteur, { premiere, geste: donnees.geste, densite: DENSITE, haut: donnees.haut });
  return (ms: number, attente: number, sortie: number) => {
    vu = peint = null; s.dessiner(ms, attente); const pose = vu as any;
    const plonge = ms - (premiere ? P.temps.premiere.insere : 0) > 575 && ms - (premiere ? P.temps.premiere.insere : 0) < 750, part = P.quitter.plonge.part;
    if (sortie) { vu = null; s.quitter(sortie * P.temps.quitter); }
    return { avant: pose?.points as number[] | undefined, points: vu?.points ?? null, dessin: vu ? [vu.nom, vu.t] : null, decouvre: sortie && plonge ? Math.max(0, (sortie - part) / (1 - part)) : sortie };
  };
}
function relever(P: any, donnees: any, premiere: boolean) {
  const grain = acteur(P, donnees, premiere);
  const T = P.temps, J = P.pistes, F = donnees.photo, L = donnees.largeur, H = donnees.hauteur, plus = premiere ? T.premiere.insere : 0;
  const V: any = places(P, mesure(donnees), donnees.haut);
  const v = (t: any) => somme(t || {}, V);
  const R = T.premiere.relais, lent = plus ? R.plus : 0, l = R.a - R.de;
  const horloge = (ms: number) => { if (!plus || ms < T.premiere.a) return ms; if (ms < T.premiere.a + plus) return T.tenue - 1; const t = ms - plus; return t <= R.de ? t : t >= R.a + lent ? t - lent : R.de + ((t - R.de) * l) / (l + lent); };
  return (ms: number, attente = 0, sortie = 0) => {
    const t = horloge(ms), parti = sortie * v(P.quitter.monte), o: any = { ms, attente, sortie }; let decouvre = sortie, debout: number[] | undefined;
    { const h = J.haut, y0 = v(h.bord[0]); o.haut = [y0 + (v(h.bord[1]) - y0) * courbe(h.courbe, (t - h.de) / (h.a - h.de)) - parti]; }
    { const s = J.sol, p = pose(s.poses, t), q = s.fluide; o.sol = p && [L / 2, V.sol + v(p.y) + courbe(q.courbe, (t - q.de) / (q.a - q.de)) * v(q.y) + sortie * v(q.y), P.papiers.sol.pente + p.r]; }
    P.papiers.bandes.forEach((b: any, i: number) => { const p = pose(J['bande' + (i + 1)], t), n = J.envol; o['bande' + (i + 1)] = p && [L / 2 + v(p.x), v(b.y) + v(p.y) + courbe(n.courbe, (t - n.de) / (n.a - n.de)) * v(n.bandes) - parti, b.pente * V.pente + p.r, p.e, p.ombre]; });
    o.eclats = null; if (!sortie) for (const [q, z] of J.eclats) if (q <= t + 1) o.eclats = z;
    { const g = grain(ms, attente, sortie); o.grain = g.points; o.dessin = g.dessin; decouvre = g.decouvre; debout = g.avant; }
    { let p = pose(J.feuille.poses, t); const q = J.feuille.tire, k = entre(J.feuille.bord, t);
      if (p && debout && !V.large && t >= q.de && t < q.a) { const [x, y, a, b] = debout, e = Math.hypot(a - x, b - y) / ((240 / 256) * V.S); p = { ...p, y: { cte: Math.min(v(p.y), y - q.tete * V.S * e - F.cy - F.h / 2) } }; } // le grain tel que le vrai code vient de le dessiner
      o.feuille = p && [F.cx + v(p.x), F.cy + v(p.y), F.angle + p.r, p.e, p.ombre]; o.bord = [sortie ? Math.max(k, 0) + decouvre * 1.06 : k]; }
    return o;
  };
}
const etats = [
  { geste: 'photo', largeur: 390, hauteur: 844, haut: 47, photo: { cx: 195, cy: 391, w: 362, h: 350, angle: -1.5 }, grain: { x: 232, y: 470, taille: 152 } },
  { geste: 'latte', largeur: 320, hauteur: 568, haut: 20, photo: { cx: 160, cy: 280, w: 292, h: 160, angle: -1.5 }, grain: { x: 200, y: 80, taille: 112 } },
  { geste: 'orient', largeur: 430, hauteur: 932, haut: 59, photo: { cx: 215, cy: 480, w: 330, h: 400, angle: -2 }, grain: { x: 318.4, y: 120.7, taille: 96 } }];
const cas = etats.flatMap((donnees) => [false, true].map((premiere) => { const f = relever(poses, donnees, premiere), fin = poses.temps.duree + (premiere ? poses.temps.premiere.insere + poses.temps.premiere.relais.plus : 0), images: any[] = [];
  for (let ms = 0; ms < fin; ms += 20) images.push(f(ms));
  images.push(f(fin - 5)); // à la toute fin, le site a déjà rendu la page
  for (const a of [500, 1000, 1800, 3000, 5000]) images.push(f(poses.temps.tenue + (premiere ? poses.temps.premiere.insere : 0) - 1, a));
  for (const ms of [200, 480, 690]) for (const s of [0.2, 0.6, 0.95]) images.push(f(ms + (premiere ? poses.temps.premiere.insere : 0), 0, s));
  return { donnees, premiere, images }; }));
writeFileSync('mobile/ios/tests/fixtures/intro-places.json', JSON.stringify({ cas }));
console.log(cas.reduce((n, c) => n + c.images.length, 0), 'images');
