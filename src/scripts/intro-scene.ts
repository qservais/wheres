// « Le grain colle la une » : les papiers et le grain de l'introduction, dessinés sur le vrai Accueil, qui ne bouge jamais dessous.
// Les papiers bougent en stop motion ; le grain, lui, est redessiné à chaque image par son moteur (scripts/grain).
// Tout se lit dans public/motion/intro/poses.json (temps, places, angles, ordre), la même partition que l'app iPhone (LaunchIntro.swift).
// Ici, seulement la façon de lire et de dessiner. Quand jouer et quoi mesurer : intro.ts.

import type { NomGeste } from './grain/gestes';
import { lirePiste, type Piste as Courbes } from './grain/moteur';

type Somme = Record<string, number>;
type Pose = { x?: Somme; y?: Somme; r?: number; e?: number; ombre?: number };
type PoseGrain = { x?: Somme; pieds?: Somme; r?: number; e?: number; ombre?: number; vers?: number; cache?: number; sommet?: number; bas?: number; choc?: true };
type Piste<T = Pose> = [number, T | null][];
type Courbe = [number, number, number, number];
type Temps = [number, number][];
type Bord = { dents: number; fibre: number };
type Bande = { mot: string; papier: string; encre: string; bord: string; y: Somme; h: number; pente: number; graine: number; texte: { x: number; y: number }; scotch: { x: number; y: number; w: number; h: number; angle: number } };
type Regle = { nom: string; min?: Somme[]; max?: Somme[]; plafond?: Somme };
type Fluide = [number, PoseGrain][];
export type Geste = 'photo' | 'latte' | 'lookout' | 'orient' | 'walk' | 'celebrate';
export type Partition = {
  temps: { duree: number; contact: number; tenue: number; premiere: { insere: number; a: number; relais: { de: number; a: number; plus: number } }; quitter: number };
  couleurs: Record<string, string>; ombre: { x: number; y: number };
  regles: Regle[]; large: { si: Somme; geste: NomGeste; gants: NomGeste; miroir: boolean; regles: Regle[] };
  papiers: {
    haut: Bord & { graine: number; ombre: number };
    sol: Bord & { couleur: string; graine: number; pente: number; trame: { couleur: string; opacite: number; pas: number; rayon: number; rangs: number; depart: number; interligne: number; force: number } };
    bandes: Bande[];
    feuille: Bord & { papier: string; encre: string; deborde: number; marge: number; graine: number; trame: { pas: number; angle: number; couverture: number; gamma: [number, number]; negatif: number; bas: number; haut: number }; sansImage: { pas: number; rayon: number; encre: string } };
    eclats: { couleur: string; coins: [number, number][]; rentre: number; ecart: number; sort: number; eventail: number; court: number; long: number; largeur: [number, number]; loin: number };
  };
  pistes: {
    haut: { courbe: Courbe; de: number; a: number; bord: [Somme, Somme] };
    sol: { poses: Piste; fluide: { de: number; a: number; courbe: Courbe; y: Somme } };
    bande1: Piste; bande2: Piste; envol: { de: number; a: number; courbe: Courbe; bandes: Somme };
    grand: { geste: NomGeste; gants: NomGeste; temps: Temps; lache: number; poses: Fluide; fin: number; touche: number; part: number; chute: { de: number; a: number } };
    petit: { dessus: Fluide; depuis: { x: Somme; y: Somme }; poses: Fluide };
    feuille: { tire: { de: number; a: number; tete: number }; poses: Piste; bord: [number, number][] };
    eclats: Piste<string>;
  };
  premiere: { geste: NomGeste; temps: Temps; relais: number; suite: Temps; poses: Fluide }; attente: { tour: number; geste: number; e: number };
  quitter: { monte: Somme; grain: Somme; plonge: { part: number } };
  gestes: Record<Geste, { temps: Temps; sommet: number }>;
  dessins: { case: number; pied: number };
};
export type Logo = Record<string, { d: string; coupe?: string }[]>;
/** Ce que la page a sous la couche, en points d'écran. `focal` : le point de cadrage de la photo, de 0 à 1. `bord` : son cadre blanc. `entiere` : un timbre ou un sticker, montré sans rien couper. */
export type Mesure = {
  largeur: number; hauteur: number;
  photo: { cx: number; cy: number; w: number; h: number; angle: number; bord: number; focal: [number, number]; entiere?: boolean };
  grain: { x: number; y: number; taille: number };
};
type Dessin = HTMLCanvasElement;

const RAD = Math.PI / 180, borne = (x: number) => Math.min(1, Math.max(0, x));
export const somme = (t: Somme, v: Somme) => Object.keys(t).reduce((r, k) => r + t[k] * (k === 'cte' ? 1 : v[k]), 0);
const tourne = (x: number, y: number, a: number) => { const c = Math.cos(a * RAD), s = Math.sin(a * RAD); return [x * c - y * s, x * s + y * c]; };
const hasard = (g: number) => () => { g = (g * 1664525 + 1013904223) >>> 0; return g / 4294967296; };
/** Une courbe cubique de CSS, résolue par moitiés. */
export function courbe([a, b, c, d]: Courbe, x: number) {
  if (x <= 0 || x >= 1) return borne(x);
  const z = (p: number, q: number, t: number) => 3 * (1 - t) ** 2 * t * p + 3 * (1 - t) * t * t * q + t ** 3;
  let lo = 0, hi = 1;
  for (let i = 0; i < 24; i++) { const t = (lo + hi) / 2; if (z(a, c, t) < x) lo = t; else hi = t; }
  return z(b, d, (lo + hi) / 2);
}
/** La dernière pose atteinte ; ce qu'elle ne dit pas reste celui de la pose d'avant. `null` : la pièce n'est plus là. */
export function pose(piste: Piste, t: number): Pose | null {
  let p: Pose | null = null;
  for (const [q, v] of piste) { if (q > t + 1) break; p = v ? { ...(p ?? {}), ...v } : null; }
  return p;
}
const entre = (pts: [number, number][], t: number) => {
  if (t <= pts[0][0]) return pts[0][1];
  for (let i = 1; i < pts.length; i++) if (t < pts[i][0]) { const [a, b] = [pts[i - 1], pts[i]]; return a[1] + ((b[1] - a[1]) * (t - a[0])) / (b[0] - a[0]); }
  return pts[pts.length - 1][1];
};
/** Le grain, lui, ne s'arrête pas : chaque grandeur passe d'une pose à l'autre sur la courbe de ses gestes. `v` : la valeur d'une place. */
export function fluide(piste: Fluide, v: (t: Somme) => number) {
  const l: Record<string, Courbes> = {};
  for (const [t, { choc, ...p }] of piste) for (const [k, x] of Object.entries(p)) (l[k] ??= []).push(choc ? [t, typeof x === 'number' ? x : v(x), 1] : [t, typeof x === 'number' ? x : v(x)]);
  return (t: number) => Object.fromEntries(Object.entries(l).map(([k, c]) => [k, lirePiste(c, t)])) as Record<'x' | 'pieds' | 'r' | 'e' | 'ombre' | 'vers' | 'cache' | 'sommet' | 'bas', number>;
}
/** Les places d'un écran, dans l'ordre des règles : chacune peut se servir des précédentes. */
export function places(P: Partition, m: Mesure, haut = 0): Somme {
  const { photo: f, grain: g } = m;
  const V: Somme = { L: m.largeur, H: m.hauteur, haut, px: f.cx, py: f.cy, pw: f.w, ph: f.h, gs: g.taille, gx: g.x + g.taille / 2, gy: g.y + g.taille / 2 };
  const calculer = (regles: Regle[]) => { for (const r of regles) {
    V[r.nom] = Math[r.min ? 'min' : 'max'](...(r.min ?? r.max)!.map((t) => somme(t, V)));
    if (r.plafond) V[r.nom] = Math.min(V[r.nom], somme(r.plafond, V));
  } };
  calculer(P.regles);
  V.large = +(somme(P.large.si, V) > 0);
  if (V.large) calculer(P.large.regles);
  return V;
}

type Points = [number, number][];
// Un bord déchiré, de x0 à x1 autour de y = 0 : l'encre s'arrête à la première ligne, la fibre claire dépasse jusqu'à la seconde.
function dechire(x0: number, x1: number, graine: number, { dents, fibre }: Bord, sens: 1 | -1): [Points, Points] {
  const h = hasard(graine), a: Points = [], b: Points = [];
  let v = 0;
  for (let x = x0; x <= x1 + 8; x += 4 + h() * 6) { v = v * 0.82 + (h() - 0.5) * dents; const w = Math.sin(x / 47 + graine) * 2.2 + v; a.push([x, w]); b.push([x + h() * 2, w + sens * (1.2 + h() * fibre)]); }
  return [a, b];
}
type Ctx = CanvasRenderingContext2D;
const trace = (c: Ctx, haut: Points, bas: Points = []) => { c.beginPath(); for (const [x, y] of haut) c.lineTo(x, y); for (let i = bas.length; i--;) c.lineTo(...bas[i]); c.closePath(); };
function toile(w: number, h: number, d: number): [HTMLCanvasElement, Ctx] {
  const t = document.createElement('canvas');
  t.width = Math.ceil(w * d); t.height = Math.ceil(h * d);
  const c = t.getContext('2d', { willReadFrequently: false })!;
  c.scale(d, d);
  return [t, c];
}
const pois = (c: Ctx, x: number, y: number, r: number) => { c.moveTo(x + r, y); c.arc(x, y, r, 0, 7); };
function silhouette(img: Dessin, w: number, h: number, couleur: string, d: number) {
  const [t, c] = toile(w, h, d);
  c.drawImage(img, 0, 0, w, h); c.globalCompositeOperation = 'source-in'; c.fillStyle = couleur; c.fillRect(0, 0, w, h);
  return t;
}
const rvb = (hex: string) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16));

export type Scene = ReturnType<typeof creer>;
export function creer(hote: HTMLElement, P: Partition, logo: Logo, m: Mesure, { image: instant, surToile }: Pick<typeof import('./grain/lecteur'), 'image' | 'surToile'>, o: { premiere: boolean; geste: Geste; densite: number; haut?: number }) {
  const T = P.temps, J = P.pistes, C = P.couleurs, G = P.gestes[o.geste], D = P.dessins, F = m.photo;
  const L = m.largeur, H = m.hauteur, d = o.densite, plus = o.premiere ? T.premiere.insere : 0;
  const V = places(P, m, o.haut), v = (t: Somme = {}) => somme(t, V);

  // Où le petit grain sort de derrière la photo : le point de sa trajectoire qui passe sur le bord.
  const A = [v(J.petit.depuis.x), v(J.petit.depuis.y)], B = [V.gx, V.gy], sur = (k: number) => [B[0] + (A[0] - B[0]) * k, B[1] + (A[1] - B[1]) * k];
  const dedans = (k: number) => { const [x, y] = sur(k), [a, b] = tourne(x - F.cx, y - F.cy, -F.angle); return Math.abs(a) < F.w / 2 && Math.abs(b) < F.h / 2; };
  const dessus = dedans(0); // il se pose sur la photo : il ressort par le bas de la feuille et remonte avec la déchirure
  let recul = 0;
  if (!dessus) { let lo = 0, hi = 1; for (let i = 0; i < 24; i++) { const k = (lo + hi) / 2; if (dedans(k)) hi = k; else lo = k; } recul = hi; }

  // ── Les papiers, dessinés une fois ──
  const [vue, c] = toile(L, H, d);
  vue.className = 'wc-intro'; hote.appendChild(vue);
  const M = 40, large = L + 2 * M, papierHaut = dechire(-M, L + M, P.papiers.haut.graine, P.papiers.haut, 1);
  const sol = (() => {
    const p = P.papiers.sol, q = p.trame, h = H - V.sol + 2 * M + L * Math.tan(Math.abs(p.pente) * RAD), [t, k] = toile(large, h, d), [a, b] = dechire(-M, L + M, p.graine, p, -1), fond: Points = [[-M, H], [L + M, H]];
    k.translate(M, M);
    k.fillStyle = C.fibre; trace(k, b, fond); k.fill();
    k.fillStyle = C[p.couleur]; trace(k, a, fond); k.fill();
    k.fillStyle = C[q.couleur]; k.globalAlpha = q.opacite; k.beginPath();
    for (let j = 0; j < q.rangs; j++) for (let x = -M + ((j % 2) * q.pas) / 2; x < L + M; x += q.pas) pois(k, x, q.depart + j * q.interligne, q.rayon * (1 - j / q.rangs) ** q.force);
    k.fill();
    return { t, h };
  })();
  const bandes = P.papiers.bandes.map((p) => {
    const K = V.K, h = p.h * K, [t, k] = toile(large, h + 2 * M, d), en = (l: Points, y: number): Points => l.map(([x, z]) => [x, z + y]);
    k.translate(M, M + h / 2);
    const [a1, b1] = dechire(-M, L + M, p.graine, P.papiers.haut, -1), [a2, b2] = dechire(-M, L + M, p.graine + 5, P.papiers.haut, 1);
    k.fillStyle = C[p.bord]; trace(k, en(b1, -h / 2), en(b2, h / 2)); k.fill();
    k.fillStyle = C[p.papier]; trace(k, en(a1, -h / 2), en(a2, h / 2)); k.fill();
    k.save(); k.translate(L / 2 - p.texte.x * K, -p.texte.y * K); k.scale(K, K); k.fillStyle = C[p.encre];
    for (const l of logo[p.mot]) { k.save(); if (l.coupe) k.clip(new Path2D(l.coupe)); k.fill(new Path2D(l.d), 'evenodd'); k.restore(); }
    k.restore();
    const s = p.scotch, w = (s.w * K) / 2, e = (s.h * K) / 2, n = 4;
    k.save(); k.translate(L / 2 + s.x * K, s.y * K); k.rotate(s.angle * RAD); k.fillStyle = C.scotch; k.beginPath();
    for (let i = 0; i <= 2 * n; i++) k.lineTo(-w + (i % 2) * 2, -e + (i * e) / n);
    for (let i = 2 * n; i >= 0; i--) k.lineTo(w - (i % 2) * 2, -e + (i * e) / n);
    k.fill(); k.restore();
    return { t, o: silhouette(t, large, h + 2 * M, C.ombre, d), h: h + 2 * M, y: v(p.y), pente: p.pente };
  });

  // ── La feuille du jour : la photo de la page, au même cadre et au même point, imprimée en deux encres ──
  const Q = P.papiers.feuille, bordFeuille = dechire(-F.w / 2 - 6, F.w / 2 + 6, Q.graine, Q, 1), df = Math.min(d, 2); // une trame de 3,7 points n'a pas besoin de plus
  let feuille: HTMLCanvasElement | null = null;
  function imprimer(img: HTMLImageElement | null) {
    const [t, k] = toile(F.w, F.h, df), bord = Math.max(F.bord, Q.marge), w = F.w - 2 * bord, h = F.h - 2 * bord; // un tirage a toujours sa marge blanche
    k.fillStyle = C[Q.papier]; k.fillRect(0, 0, F.w, F.h);
    if (!img) {
      const s = Q.sansImage;
      k.fillStyle = C[Q.encre]; k.fillRect(bord, bord, w, h); k.fillStyle = C[s.encre]; k.beginPath();
      for (let j = 0, y = s.pas / 2; y < F.h - bord - s.rayon; y += s.pas / 2, j++) for (let x = (j % 2 ? 1 : 0.5) * s.pas; x < F.w - bord - s.rayon; x += s.pas) if (x > bord + s.rayon && y > bord + s.rayon) pois(k, x, y, s.rayon);
      k.fill();
    } else {
      const W = Math.round(w * df), Z = Math.round(h * df), [u, q] = toile(W, Z, 1), iw = img.naturalWidth || 1, ih = img.naturalHeight || 1, e = F.entiere ? 0.94 * Math.min(W / iw, Z / ih) : Math.max(W / iw, Z / ih);
      q.fillStyle = C[Q.papier]; q.fillRect(0, 0, W, Z);
      q.drawImage(img, (W - iw * e) * F.focal[0], (Z - ih * e) * F.focal[1], iw * e, ih * e);
      const px = q.getImageData(0, 0, W, Z);
      tramer(px, { ...Q.trame, pas: Q.trame.pas * Math.max(1, F.w / 390) }, df, rvb(C[Q.encre]), rvb(C[Q.papier]));
      q.putImageData(px, 0, 0); k.drawImage(u, bord, bord, w, h);
    }
    feuille = t;
  }

  // ── Le grain : dessiné à chaque image dans une toile à part, puis posé d'un bloc avec son ombre ──
  const [atelier, k0] = toile(1.5 * V.S, 1.5 * V.S, d);
  /** `x`, `y` : le point du dessin (128, `ancre`) à l'écran ; `S` : la taille de son carré. */
  function poser(nom: NomGeste, t: number, x: number, y: number, S: number, ancre: number, { r = 0, e = 1, ombre = 0, vole = false, papier = true, miroir = false }) {
    const c0 = 0.75 * V.S, X = Math.round((x - c0) * d) / d, Y = Math.round((y - (ancre / D.case - 0.5) * S - c0) * d) / d, k = S / D.case;
    k0.setTransform(d, 0, 0, d, 0, 0); k0.clearRect(0, 0, 1.5 * V.S, 1.5 * V.S);
    k0.translate(x - X, y - Y); k0.rotate(r * RAD); k0.scale((miroir ? -k : k) / e, k * e); k0.translate(-D.case / 2, -ancre);
    surToile(k0, instant(nom, t, vole), papier);
    c.save();
    if (ombre > 0.2) { c.shadowColor = C.ombre; c.shadowOffsetX = ombre * P.ombre.x * d; c.shadowOffsetY = ombre * P.ombre.y * d; }
    c.drawImage(atelier, X, Y, 1.5 * V.S, 1.5 * V.S);
    c.restore();
  }
  const temps = (l: Temps, t: number) => lirePiste(l, t);
  const entree = fluide(J.grand.poses, v), saut = fluide(dessus ? J.petit.dessus : J.petit.poses, v), choc = (dessus ? J.petit.dessus : J.petit.poses).find(([, p]) => p.choc)![0], salut = fluide(P.premiere.poses, v);
  const T0 = T.tenue - 1, atterri = plus && P.premiere.poses[P.premiere.poses.length - 1][0], repris = P.premiere.suite[P.premiere.suite.length - 1][0]; // à la première ouverture, tous les jours reprend là
  const Q0 = V.large ? P.large : J.grand; // sur un écran large, la photo est à côté de lui : il la colle par le côté, tourné vers elle
  let gants: (() => void) | null = null; // ses gants, à plat sur la feuille : dessinés après elle
  /** Une seule image du grain à la fois : le grand jusqu'à sa cachette, le petit ensuite. Rend ce que la feuille découvre si l'on quitte. */
  function grand(t: number, mur: number, attente: number, sortie: number) {
    const debut = plus > 0 && mur < atterri, ici = plus && mur < T.premiere.a + plus ? mur - plus : t; // le temps du corps, sans la pause des papiers
    gants = null;
    if (mur < J.grand.poses[0][0] || t >= J.grand.fin) return null;
    const p = debut ? salut(mur) : entree(ici), souffle = attente && Math.sin((attente / P.attente.tour) * 2 * Math.PI);
    const salue = plus > 0 && mur < P.premiere.relais, fini = J.grand.temps[J.grand.temps.length - 1][1];
    let tg = (salue ? temps(P.premiere.temps, mur) : plus && mur < repris ? temps(P.premiere.suite, mur) : temps(J.grand.temps, ici)) + souffle * P.attente.geste;
    let { vers } = p, fuite = 0, decouvre = sortie;
    if (sortie) { // s'il plonge déjà, il finit d'abord derrière la feuille
      const z = P.quitter.plonge, e = vers > 0 ? sortie / z.part : sortie;
      if (vers > 0) decouvre = Math.max(0, (sortie - z.part) / (1 - z.part));
      if (e >= 1) return decouvre;
      if (vers > 0) { vers = Math.max(e, vers); tg += (fini - tg) * e; } else fuite = e * v(P.quitter.grain);
    }
    const entreDeux = (a: number, b: number) => a + (b - a) * vers, S = entreDeux(V.S, V.S2); // de sa place à sa cachette, derrière la photo : il rapetisse en reculant
    const pose = (nom: NomGeste, ombre: number, papier: boolean) => poser(nom, tg, entreDeux(p.x, V.x2), entreDeux(p.pieds, V.y2 + (D.pied / D.case - 0.5) * V.S2) + fuite, S, D.pied, { vole: mur < J.grand.touche || t >= J.grand.part || sortie > 0, r: p.r, e: p.e * (1 + souffle * P.attente.e), ombre, papier, miroir: !!V.large && P.large.miroir });
    pose(salue ? P.premiere.geste : Q0.geste, p.ombre, true);
    if (!salue && tg < J.grand.lache) gants = () => pose(Q0.gants, 0, false);
    return decouvre;
  }
  function petit(t: number) {
    const e = globalThis.devicePixelRatio || 1, pose = saut(t), [x, y] = sur(recul * (pose.cache ?? 0));
    if (t >= T.duree - 20) { // la dernière image tombe sur la même grille que celle de la page, qui prend sa place
      const n = (z: number) => Math.round(z * e) / e, X = n(m.grain.x), Y = n(m.grain.y), L0 = n(m.grain.x + V.gs) - X;
      c.save(); c.translate(X, Y); c.scale(L0 / D.case, L0 / D.case); surToile(c, instant(o.geste, temps(G.temps, T.duree))); c.restore();
      return;
    }
    const bas = (D.pied / D.case - 0.5) * V.gs;
    poser(o.geste, temps(G.temps, t), x, y + bas + (dessus ? pose.bas : -pose.sommet * G.sommet) * V.gs, V.gs, D.pied, { r: pose.r, e: pose.e, vole: t < choc });
  }
  // ── Une image ──
  const avecOmbre = (ombre: Dessin, dy: number | undefined, dessin: (i: Dessin) => void) => { if (dy) { c.save(); c.translate(dy * P.ombre.x, dy * P.ombre.y); dessin(ombre); c.restore(); } };
  function laFeuille(p: Pose, decouverte: number) { // de bas en haut
    if (!feuille || decouverte >= 1.05) return;
    const w = F.w / 2, h = F.h / 2, yb = h + Q.deborde - decouverte * (F.h + Q.deborde + 6), [a, b] = bordFeuille.map((l) => l.map(([x, y]): [number, number] => [Math.max(-w, Math.min(w, x)), Math.max(-h, y + yb)]));
    const base = () => { c.translate(F.cx + v(p.x), F.cy + v(p.y)); c.rotate((F.angle + (p.r ?? 0)) * RAD); c.scale(p.e ?? 1, p.e ?? 1); };
    const forme = (l: Points) => trace(c, [[w, -h], [-w, -h], ...l]);
    if (p.ombre) { c.save(); c.translate(p.ombre * P.ombre.x, p.ombre * P.ombre.y); base(); forme(b); c.fillStyle = C.ombre; c.fill(); c.restore(); }
    c.save(); base(); forme(b); c.fillStyle = C[Q.papier]; c.fill(); forme(a); c.clip(); c.drawImage(feuille, -w, -h, F.w, F.h);
    if (yb > h) c.fillRect(-w, h, F.w, yb - h + 12);
    c.restore();
  }
  function eclats(etat: string) {
    const q = P.papiers.eclats, loin = etat === 'loin';
    c.save(); c.translate(F.cx, F.cy); c.rotate(F.angle * RAD); c.fillStyle = C[q.couleur];
    for (const [sx, sy] of q.coins) for (const e of [-1, 0, 1]) {
      const n = e ? q.court : q.long, r0 = loin ? n + 3 : 0, r1 = loin ? n + q.loin : n, [w0, w1] = q.largeur.map((x) => (loin ? x * 0.65 : x));
      c.save(); c.translate(sx * (F.w / 2 - q.rentre) + e * q.ecart, sy * (F.h / 2 + q.sort)); c.rotate(Math.atan2(sy, sx * 0.3 + e * q.eventail));
      trace(c, [[r0, -w0], [r1, -w1], [r1 + 2, w1], [r0, w0]]); c.fill(); c.restore();
    }
    c.restore();
  }

  /** `t` : temps de la partition. `mur` : temps écoulé, première ouverture comprise. `sortie` : de 0 à 1 quand on touche l'écran. */
  function image(t: number, mur: number, attente: number, sortie: number) {
    c.setTransform(d, 0, 0, d, 0, 0); c.clearRect(0, 0, L, H);
    if (t >= T.duree - 1 || sortie >= 1) return;
    const parti = sortie * v(P.quitter.monte);
    let decouvre = sortie;
    { // le papier Crema, plein écran, qui part vers le haut
      const h = J.haut, k = courbe(h.courbe, (t - h.de) / (h.a - h.de)), y0 = v(h.bord[0]), y = y0 + (v(h.bord[1]) - y0) * k - parti;
      if (y > -20) {
        const [a, b] = papierHaut, en = (l: Points, dy = 0) => l.map(([x, z]): [number, number] => [x + dy * P.ombre.x, z + y + dy * P.ombre.y]), f: Points = [[-M, -M], [L + M, -M]];
        if (y < H) { c.fillStyle = C.ombre; trace(c, f, en(b, P.papiers.haut.ombre)); c.fill(); c.fillStyle = C.fibreSurClair; trace(c, f, en(b)); c.fill(); }
        c.fillStyle = C.crema; trace(c, f, en(a)); c.fill();
      }
    }
    const s = pose(J.sol.poses, t);
    if (s) {
      const g = J.grand.chute, chute = Math.max(0, entree(Math.min(g.a, Math.max(g.de, t))).pieds - V.pieds); // le sol cède avec ses pieds : ils ne le quittent pas
      const q = J.sol.fluide, y = V.sol + chute + v(s.y) + (courbe(q.courbe, (t - q.de) / (q.a - q.de)) + sortie) * v(q.y);
      if (y < H + M) { c.save(); c.translate(L / 2, y); c.rotate((P.papiers.sol.pente + (s.r ?? 0)) * RAD); c.drawImage(sol.t, -L / 2 - M, -M, large, sol.h); c.restore(); }
    }
    bandes.forEach((b, i) => {
      const p = pose(i ? J.bande2 : J.bande1, t);
      if (!p) return;
      const n = J.envol, x = L / 2 + v(p.x), y = b.y + v(p.y) + courbe(n.courbe, (t - n.de) / (n.a - n.de)) * v(n.bandes) - parti;
      const f = (u: Dessin) => { c.save(); c.translate(x, y); c.rotate((b.pente * V.pente + (p.r ?? 0)) * RAD); c.scale(p.e ?? 1, p.e ?? 1); c.drawImage(u, -L / 2 - M, -b.h / 2, large, b.h); c.restore(); };
      avecOmbre(b.o, p.ombre, f); f(b.t);
    });
    if (!sortie) { let e: string | null = null; for (const [q, z] of J.eclats) if (q <= t + 1) e = z; if (e) eclats(e); }
    decouvre = grand(t, mur, attente, sortie) ?? sortie;
    if (!sortie && t >= J.petit.poses[0][0]) petit(t); // si l'on quitte, la page a déjà rendu le sien
    let p = pose(J.feuille.poses, t); const k = entre(J.feuille.bord, t), q = J.feuille.tire;
    if (p && !V.large && t >= q.de && t < q.a) { // la photo tombe à sa suite, au ras de son chapeau : jamais sur son visage
      const g = entree(t);
      p = { ...p, y: { cte: Math.min(v(p.y), g.pieds - q.tete * V.S * g.e - F.cy - F.h / 2) } };
    }
    if (p) laFeuille(p, sortie ? Math.max(k, 0) + decouvre * 1.06 : k);
    gants?.();
  }
  const R = T.premiere.relais, lent = plus ? R.plus : 0; // la première fois, le relais du grain prend son temps
  const enPartition = (ms: number) => {
    if (!plus || ms < T.premiere.a) return ms;
    if (ms < T.premiere.a + plus) return T.tenue - 1;
    const t = ms - plus, l = R.a - R.de;
    return t <= R.de ? t : t >= R.a + lent ? t - lent : R.de + ((t - R.de) * l) / (l + lent);
  };
  let ici = 0, att = 0;
  return {
    duree: T.duree + plus + lent, contact: T.contact + plus, tenue: T.tenue + plus - 1, sortie: T.quitter,
    imprimer,
    dessiner(ms: number, attente = 0) { ici = ms; att = attente; image(enPartition(ms), ms, attente, 0); },
    /** La sortie, d'où qu'on en soit : `ms` de 0 à `sortie`. */
    quitter(ms: number) { image(enPartition(ici), ici, att, Math.max(0.001, borne(ms / T.quitter))); },
    retirer() { vue.remove(); },
  };
}

/** Deux encres : gris étirés, courbe réglée pour une même part d'encre quelle que soit la photo, points en biais. Un dessin au trait sur papier clair passe en négatif. */
export function tramer(px: ImageData, q: Partition['papiers']['feuille']['trame'], densite: number, encre: number[], papier: number[]) {
  const { data: a, width: W, height: Z } = px, n = W * Z, g = new Float32Array(n), histo = new Uint32Array(256);
  for (let i = 0; i < n; i++) { g[i] = 0.3 * a[4 * i] + 0.59 * a[4 * i + 1] + 0.11 * a[4 * i + 2]; histo[g[i] | 0]++; }
  const seuil = (f: number) => { let s = 0; for (let i = 0; i < 256; i++) if ((s += histo[i]) >= f * n) return i; return 255; };
  const lo = seuil(q.bas), hi = Math.max(lo + 1, seuil(q.haut));
  let moy = 0, vus = 0;
  for (let i = 0; i < n; i += 7) { moy += borne((g[i] - lo) / (hi - lo)); vus++; }
  moy /= vus || 1;
  const negatif = moy > q.negatif;
  if (negatif) moy = 1 - moy;
  const gamma = Math.min(q.gamma[1], Math.max(q.gamma[0], Math.log(1 - q.couverture) / Math.log(Math.min(0.99, Math.max(0.01, moy))))); // une photo pâle prend plus d'encre : jamais une feuille presque blanche
  const ton = Float32Array.from({ length: 256 }, (_, i) => { const b = borne((i - lo) / (hi - lo)); return (negatif ? 1 - b : b) ** gamma; });
  const pas = q.pas * densite, ca = (Math.cos(q.angle * RAD) * 2 * Math.PI) / pas, sa = (Math.sin(q.angle * RAD) * 2 * Math.PI) / pas;
  // cos(a + b) : quatre tables au lieu de deux cosinus par point.
  const table = (f: (x: number) => number, k: number, l: number) => Float32Array.from({ length: l }, (_, x) => f(x * k));
  const cx1 = table(Math.cos, ca, W), sx1 = table(Math.sin, ca, W), cy1 = table(Math.cos, sa, Z), sy1 = table(Math.sin, sa, Z);
  const cx2 = table(Math.cos, sa, W), sx2 = table(Math.sin, sa, W), cy2 = table(Math.cos, ca, Z), sy2 = table(Math.sin, ca, Z);
  for (let y = 0, i = 0; y < Z; y++) for (let x = 0; x < W; x++, i++) {
    const s = (cx1[x] * cy1[y] - sx1[x] * sy1[y] + cy2[y] * cx2[x] + sy2[y] * sx2[x]) / 4 + 0.5, k = borne(((s - ton[g[i] | 0]) * pas) / 3 + 0.5);
    for (let j = 0; j < 3; j++) a[4 * i + j] = papier[j] + (encre[j] - papier[j]) * k;
  }
}
