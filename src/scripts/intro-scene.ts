// « Le grain colle la une » : les papiers et le grain de l'introduction, dessinés sur le vrai Accueil, qui ne bouge jamais dessous.
// Les papiers bougent en stop motion ; le grain, lui, est redessiné à chaque image par son moteur (scripts/grain).
// Tout se lit dans public/motion/intro/poses.json (temps, places, angles, ordre), la même partition que l'app iPhone (LaunchIntro.swift).
// Ici, seulement la façon de lire et de dessiner. Quand jouer et quoi mesurer : intro.ts.

import type { NomGeste } from './grain/gestes';
import { lirePiste, type Piste as Courbes } from './grain/moteur';

type Somme = Record<string, number>;
type Pose = { x?: Somme; y?: Somme; r?: number; e?: number; ombre?: number };
type Grandeurs = { x?: Somme; y?: Somme; pieds?: Somme; r?: number; e?: number; ombre?: number; cache?: number; sommet?: number; bas?: number; choc?: true };
type Piste<T = Pose> = [number, T | null][];
type Courbe = [number, number, number, number];
type Temps = [number, number][];
type Bord = { dents: number; fibre: number };
type Bande = { mot: string; papier: string; encre: string; bord: string; y: Somme; h: number; pente: number; graine: number; texte: { x: number; y: number }; scotch: { x: number; y: number; w: number; h: number; angle: number } };
type Regle = { nom: string; min?: Somme[]; max?: Somme[]; plafond?: Somme };
type Fluide = [number, Grandeurs][];
/** Un jeu entier, lu seul : la première ouverture, ou tous les jours. */
type Jeu = {
  duree: number; contact: number; tenue: number;
  haut: { courbe: Courbe; de: number; a: number; biais: number; monte: Somme };
  sol: { poses: Piste; sort: { de: number; a: number; courbe: Courbe } };
  bande1: Piste; bande2: Piste;
  grand: { geste: NomGeste; cote: NomGeste; depart: number; touche: number; passe: number; saute: number; fin: number; poses: Fluide };
  feuille: { poses: Fluide; coin: Temps; coupe: Temps; penche: Temps };
  petit: { dessus: Fluide; poses: Fluide; geste: Temps };
  eclats: Piste<string>;
};
export type Geste = 'photo' | 'latte' | 'lookout' | 'orient' | 'walk' | 'celebrate';
export type Partition = {
  temps: { quitter: number }; premiere: Jeu; quotidienne: Jeu;
  couleurs: Record<string, string>; ombre: { x: number; y: number }; bord: { bas: number; cote: number };
  regles: Regle[]; large: { si: Somme; miroir: boolean; regles: Regle[] };
  papiers: {
    haut: Bord & { graine: number; ombre: number };
    sol: Bord & { couleur: string; graine: number; pente: number; trame: { couleur: string; opacite: number; pas: number; rayon: number; rangs: number; depart: number; interligne: number; force: number } };
    bandes: Bande[];
    feuille: Bord & { papier: string; encre: string; deborde: number; marge: number; graine: number; trame: { pas: number; angle: number; couverture: number; gamma: [number, number]; negatif: number; bas: number; haut: number }; sansImage: { pas: number; rayon: number; encre: string } };
    eclats: { couleur: string; coins: [number, number][]; rentre: number; ecart: number; sort: number; eventail: number; court: number; long: number; largeur: [number, number]; loin: number };
  };
  quitter: { grain: Somme; plonge: { part: number } };
  gestes: Record<Geste, { de: number; sommet: number }>;
  dessins: { case: number; pied: number };
};
export type Logo = Record<string, { d: string; coupe?: string }[]>;
/** Ce que la page a sous la couche, en points d'écran. `focal` : le point de cadrage de la photo, de 0 à 1. `bord` : son cadre blanc. `entiere` : un timbre ou un sticker, montré sans rien couper. */
export type Mesure = {
  largeur: number; hauteur: number;
  photo: { cx: number; cy: number; w: number; h: number; angle: number; bord: number; focal: [number, number]; entiere?: boolean };
  grain: { x: number; y: number; taille: number };
};
/** Le ticket d'une visite, relevé sur la page sans ses rotations : chaque signe à sa place, ses cadres et ses images. x et y partent du coin du ticket. */
export type Ticket = { blocs: { centre: [number, number]; angle: number; signes: { c: string; x: number; y: number; h: number; police: string }[]; cadres: { x: number; y: number; w: number; h: number; trait: number; rayon: number }[]; images: { img: HTMLImageElement; x: number; y: number; w: number; h: number }[] }[] };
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
/** Le grain, lui, ne s'arrête pas : chaque grandeur passe d'une pose à l'autre sur la courbe de ses gestes. `v` : la valeur d'une place. */
export function fluide(piste: Fluide, v: (t: Somme) => number) {
  const l: Record<string, Courbes> = {};
  for (const [t, { choc, ...p }] of piste) for (const [k, x] of Object.entries(p)) (l[k] ??= []).push(choc ? [t, typeof x === 'number' ? x : v(x), 1] : [t, typeof x === 'number' ? x : v(x)]);
  return (t: number) => Object.fromEntries(Object.entries(l).map(([k, c]) => [k, lirePiste(c, t)])) as Record<'x' | 'y' | 'pieds' | 'r' | 'e' | 'ombre' | 'cache' | 'sommet' | 'bas', number>;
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
export function creer(hote: HTMLElement, P: Partition, logo: Logo, m: Mesure, { image: instant, surToile, GESTE }: Pick<typeof import('./grain/lecteur'), 'image' | 'surToile' | 'GESTE'>, o: { premiere: boolean; geste: Geste; densite: number; haut?: number }) {
  const J = o.premiere ? P.premiere : P.quotidienne, C = P.couleurs, G = P.gestes[o.geste], D = P.dessins, F = m.photo;
  const L = m.largeur, H = m.hauteur, d = o.densite;
  const V = places(P, m, o.haut), v = (t: Somme = {}) => somme(t, V);

  // D'où le petit grain sort : le premier point de sa trajectoire où la photo le cache encore en entier.
  const A = [V.x3, V.large ? V.gy : V.y3], B = [V.gx, V.gy], sur = (k: number) => [B[0] + (A[0] - B[0]) * k, B[1] + (A[1] - B[1]) * k];
  const dedans = (k: number, marge = 0) => { const [x, y] = sur(k), [a, b] = tourne(x - F.cx, y - F.cy, -F.angle); return Math.abs(a) < F.w / 2 - (V.large ? marge : 0) && Math.abs(b) < F.h / 2 - (V.large ? 0 : marge); };
  const dessus = dedans(0); // il se pose sur la photo : il finit de retomber quand la feuille se déchire
  let recul = 1;
  if (!dessus) for (let k = 0; k <= 1; k += 0.02) if (dedans(k, 0.55 * V.gs)) { recul = k; break; }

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
    k.save(); k.translate(V.xl - p.texte.x * K, -p.texte.y * K); k.scale(K, K); k.fillStyle = C[p.encre];
    for (const l of logo[p.mot]) { k.save(); if (l.coupe) k.clip(new Path2D(l.coupe)); k.fill(new Path2D(l.d), 'evenodd'); k.restore(); }
    k.restore();
    const s = p.scotch, w = (s.w * K) / 2, e = (s.h * K) / 2, n = 4;
    k.save(); k.translate(V.xl + s.x * K, s.y * K); k.rotate(s.angle * RAD); k.fillStyle = C.scotch; k.beginPath();
    for (let i = 0; i <= 2 * n; i++) k.lineTo(-w + (i % 2) * 2, -e + (i * e) / n);
    for (let i = 2 * n; i >= 0; i--) k.lineTo(w - (i % 2) * 2, -e + (i * e) / n);
    k.fill(); k.restore();
    return { t, o: silhouette(t, large, h + 2 * M, C.ombre, d), h: h + 2 * M, y: v(p.y), pente: p.pente };
  });

  // ── La feuille du jour : la photo de la page, au même cadre et au même point, imprimée en deux encres ──
  const Q = P.papiers.feuille, bordFeuille = dechire(-F.w / 2 - 6, F.w / 2 + 6, Q.graine, Q, 1), df = Math.min(d, 2); // une trame de 3,7 points n'a pas besoin de plus
  let feuille: HTMLCanvasElement | null = null;
  /** Deux encres sur une image, posée dans un rectangle : trame et papier. */
  function encrer(k: Ctx, img: HTMLImageElement, x: number, y: number, w: number, h: number, entiere: number, focal: [number, number]) {
    const W = Math.round(w * df), Z = Math.round(h * df), [u, q] = toile(W, Z, 1), iw = img.naturalWidth || 1, ih = img.naturalHeight || 1, e = entiere ? entiere * Math.min(W / iw, Z / ih) : Math.max(W / iw, Z / ih);
    q.fillStyle = C[Q.papier]; q.fillRect(0, 0, W, Z);
    q.drawImage(img, (W - iw * e) * focal[0], (Z - ih * e) * focal[1], iw * e, ih * e);
    const px = q.getImageData(0, 0, W, Z);
    tramer(px, { ...Q.trame, pas: Q.trame.pas * Math.max(1, F.w / 390) }, df, rvb(C[Q.encre]), rvb(C[Q.papier]));
    q.putImageData(px, 0, 0); k.drawImage(u, x, y, w, h);
  }
  /** Le ticket de la visite, aux mêmes places que sur la page : quand la feuille se déchire, chaque mot est déjà au sien. */
  function imprimerTicket(b: Ticket) {
    const [t, k] = toile(F.w, F.h, df);
    k.fillStyle = C[Q.papier]; k.fillRect(0, 0, F.w, F.h); k.textBaseline = 'alphabetic';
    for (const { centre: [x, y], angle, signes, cadres, images } of b.blocs) {
      k.save(); k.translate(x, y); k.rotate(angle * RAD); k.translate(-x, -y); k.fillStyle = k.strokeStyle = C[Q.encre];
      for (const q of cadres) { if (q.h <= q.trait) { k.fillRect(q.x, q.y, q.w, q.h); continue; } k.lineWidth = q.trait; k.beginPath(); k.roundRect(q.x + q.trait / 2, q.y + q.trait / 2, q.w - q.trait, q.h - q.trait, q.rayon); k.stroke(); }
      for (const s of signes) { k.font = s.police; const z = k.measureText('x'), A = z.fontBoundingBoxAscent, B = z.fontBoundingBoxDescent; k.fillText(s.c, s.x, s.y + (s.h * A) / (A + B)); }
      for (const q of images) encrer(k, q.img, q.x, q.y, q.w, q.h, 1, [0.5, 0.5]);
      k.restore();
    }
    feuille = t;
  }
  function imprimer(img: HTMLImageElement | null) {
    const [t, k] = toile(F.w, F.h, df), bord = Math.max(F.bord, Q.marge), w = F.w - 2 * bord, h = F.h - 2 * bord; // un tirage a toujours sa marge blanche
    k.fillStyle = C[Q.papier]; k.fillRect(0, 0, F.w, F.h);
    if (!img) {
      const s = Q.sansImage;
      k.fillStyle = C[Q.encre]; k.fillRect(bord, bord, w, h); k.fillStyle = C[s.encre]; k.beginPath();
      for (let j = 0, y = s.pas / 2; y < F.h - bord - s.rayon; y += s.pas / 2, j++) for (let x = (j % 2 ? 1 : 0.5) * s.pas; x < F.w - bord - s.rayon; x += s.pas) if (x > bord + s.rayon && y > bord + s.rayon) pois(k, x, y, s.rayon);
      k.fill();
    } else {
      encrer(k, img, bord, bord, w, h, F.entiere ? 0.94 : 0, F.focal);
    }
    feuille = t;
  }

  // ── Le grain : dessiné à chaque image dans une toile à part, puis posé d'un bloc avec son ombre ──
  const [atelier, k0] = toile(1.5 * V.S, 1.5 * V.S, d);
  /** `x`, `y` : le point du dessin (128, `ancre`) à l'écran ; `S` : la taille de son carré. */
  function poser(nom: NomGeste, t: number, x: number, y: number, S: number, ancre: number, { r = 0, e = 1, ombre = 0, vole = false, papier = true, miroir = false }) {
    const c0 = 0.75 * V.S, X = Math.round((x - c0) * d) / d, Y = Math.round((y - (ancre / D.case - 0.5) * S - c0) * d) / d, k = S / D.case;
    k0.setTransform(d, 0, 0, d, 0, 0); k0.clearRect(-1, -1, 1.5 * V.S + 3, 1.5 * V.S + 3);
    k0.translate(x - X, y - Y); k0.rotate(r * RAD); k0.scale((miroir ? -k : k) / e, k * e); k0.translate(-D.case / 2, -ancre);
    surToile(k0, instant(nom, t, vole), papier);
    c.save();
    if (ombre > 0.2) { c.shadowColor = C.ombre; c.shadowOffsetX = ombre * P.ombre.x * d; c.shadowOffsetY = ombre * P.ombre.y * d; }
    c.drawImage(atelier, X, Y, 1.5 * V.S, 1.5 * V.S);
    c.restore();
  }
  const miroir = !!V.large && P.large.miroir, geste = V.large ? J.grand.cote : J.grand.geste, fini = GESTE[geste].duree;
  const entree = fluide(J.grand.poses, v), choit = fluide(J.feuille.poses, v), N = dessus ? J.petit.dessus : J.petit.poses, saut = fluide(N, v), choc = N.find(([, p]) => p.choc)![0], sort = N[0][0];
  /** Le grand : d'un bloc, à sa taille, jusqu'à ce que la feuille le cache en entier. Rend ce que la feuille découvre si l'on quitte. */
  function grand(t: number, sortie: number) {
    if (t < J.grand.poses[0][0] || t >= J.grand.fin) return sortie;
    const p = entree(t), derriere = t >= J.grand.passe;
    let tg = t + J.grand.depart, fuite = 0, decouvre = sortie;
    if (sortie && derriere) { // il finit d'abord de se cacher
      const z = P.quitter.plonge.part;
      tg += (fini - tg) * Math.min(1, sortie / z); decouvre = Math.max(0, (sortie - z) / (1 - z));
      if (sortie >= z) return decouvre;
    } else if (sortie) fuite = sortie * v(P.quitter.grain);
    poser(geste, tg, p.x, p.pieds + fuite, V.S, D.pied, { vole: t < J.grand.touche || t >= J.grand.saute || sortie > 0, r: p.r, e: p.e, ombre: derriere ? 0 : p.ombre, miroir });
    return decouvre;
  }
  function petit(t: number) {
    const e = globalThis.devicePixelRatio || 1, tp = t - (V.large ? J.haut.biais * 0.6 : 0), pose = saut(tp), [x, y] = sur(recul * (pose.cache ?? 0)), duree = GESTE[o.geste].duree;
    if (t >= J.duree - 20) { // la dernière image tombe sur la même grille que celle de la page, qui prend sa place
      const n = (z: number) => Math.round(z * e) / e, X = n(m.grain.x), Y = n(m.grain.y), L0 = n(m.grain.x + V.gs) - X;
      c.save(); c.translate(X, Y); c.scale(L0 / D.case, L0 / D.case); surToile(c, instant(o.geste, duree)); c.restore();
      return;
    }
    const bas = (D.pied / D.case - 0.5) * V.gs, tg = G.de + (duree - G.de) * lirePiste(J.petit.geste, (tp - sort) / (J.duree - 20 - sort));
    poser(o.geste, tg, x, y + bas + (dessus ? pose.bas : -pose.sommet * G.sommet) * V.gs, V.gs, D.pied, { r: pose.r, e: pose.e, vole: tp < choc });
  }
  // ── Une image ──
  const avecOmbre = (ombre: Dessin, dy: number | undefined, dessin: (i: Dessin) => void) => { if (dy) { c.save(); c.translate(dy * P.ombre.x, dy * P.ombre.y); dessin(ombre); c.restore(); } };
  const cote = V.large ? -1 : 1; // le coin qui rebique : celui que sa main vient lisser en dernier
  function laFeuille(p: { x: number; y: number; r: number; e: number; ombre: number }, decouverte: number, coin: number) { // de bas en haut
    if (!feuille || decouverte >= 1.05) return;
    const w = F.w / 2, h = F.h / 2, yb = h + Q.deborde - decouverte * (F.h + Q.deborde + 6), [a, b] = bordFeuille.map((l) => l.map(([x, y]): [number, number] => [Math.max(-w, Math.min(w, x)), Math.max(-h, y + yb)]));
    const pli = coin * Math.min(60, 0.17 * F.w), z = (l: Points) => (pli > 0.5 ? l.map(([x, y]): [number, number] => [x, w - cote * x < pli ? Math.min(y, h + Q.deborde - pli + (w - cote * x)) : y]) : l); // le coin soulevé ne touche pas le papier
    const base = () => { c.translate(F.cx + p.x, F.cy + p.y); c.rotate((F.angle + p.r) * RAD); c.scale(p.e, p.e); };
    const forme = (l: Points) => trace(c, [[w, -h], [-w, -h], ...z(l)]);
    if (p.ombre > 0.2) { c.save(); c.translate(p.ombre * P.ombre.x, p.ombre * P.ombre.y); base(); forme(b); c.fillStyle = C.ombre; c.fill(); c.restore(); }
    c.save(); base(); forme(b); c.fillStyle = C[Q.papier]; c.fill(); c.save(); forme(a); c.clip(); c.drawImage(feuille, -w, -h, F.w, F.h);
    if (yb > h) c.fillRect(-w, h, F.w, yb - h + 12);
    c.restore();
    if (pli > 0.5) { // son dos, replié : l'ombre dessous, puis le papier
      const H1 = h + Q.deborde, x0 = cote * (w - pli), x1 = cote * w, bout: [number, number] = [cote * (w - pli * 0.8), H1 - pli * 0.8];
      c.fillStyle = C.ombre; trace(c, [[x0 - cote * 4, H1], [x1, H1 - pli - 4], [bout[0] - cote * 11, bout[1] - 9]]); c.fill();
      c.fillStyle = C.clair; trace(c, [[x0, H1], [x1, H1 - pli], bout]); c.fill();
      c.strokeStyle = C[Q.encre]; c.lineWidth = 1.4; c.lineJoin = 'round'; c.stroke(); // le pli se lit sur le papier crème comme sur la photo
    }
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

  const pente = Math.tan(Math.abs(P.papiers.sol.pente) * RAD) * L + 24, fondHaut = papierHaut[0];
  /** `t` : temps du jeu. `sortie` : de 0 à 1 quand on touche l'écran. */
  function image(t: number, sortie: number) {
    c.setTransform(d, 0, 0, d, 0, 0); c.clearRect(0, 0, L, H);
    if (t >= J.duree || sortie >= 1) return;
    const tardPetit = V.large ? J.haut.biais * 0.6 : 0, sorti = !sortie && t >= Math.max(sort + tardPetit, J.grand.passe);
    // Dans la page, à côté de la photo : il est sous le papier crème et le logo, qui le découvrent en partant. Il ne passe jamais devant eux.
    if (sorti && !dessus) petit(t);
    // Le papier Crema, plein écran, part vers le haut ; sur un écran large, son côté gauche part le premier et découvre les titres pendant que le grain saute.
    const h = J.haut, tard = V.large ? h.biais : 0, monte = (x: number) => (courbe(h.courbe, (t - h.de - tard * borne(x / L)) / (h.a - h.de)) + sortie) * v(h.monte), bordH = (x: number) => H + 14 + monte(x);
    if (Math.max(bordH(0), bordH(L)) > -30) {
      const en = (l: Points, dy = 0) => l.map(([x, z]): [number, number] => [x + dy * P.ombre.x, z + bordH(x) + dy * P.ombre.y]), f: Points = [[-M, -3 * H], [L + M, -3 * H]];
      if (Math.min(bordH(0), bordH(L)) < H) { c.fillStyle = C.ombre; trace(c, f, en(papierHaut[1], P.papiers.haut.ombre)); c.fill(); c.fillStyle = C.fibreSurClair; trace(c, f, en(papierHaut[1])); c.fill(); }
      c.fillStyle = C.crema; trace(c, f, en(fondHaut)); c.fill();
    }
    const s = pose(J.sol.poses, t);
    if (s) {
      const q = J.sol.sort, y = V.sol + v(s.y) + (courbe(q.courbe, (t - q.de) / (q.a - q.de)) + sortie) * (H - V.sol + pente);
      if (y < H + M) { c.save(); c.translate(L / 2, y); c.rotate((P.papiers.sol.pente + (s.r ?? 0)) * RAD); c.drawImage(sol.t, -L / 2 - M, -M, large, sol.h); c.restore(); }
    }
    // Le logo reste tant que son papier est là : le bord qui monte l'emporte, les deux bandes d'un bloc. Jamais de papier vide au-dessus de la photo.
    bandes.forEach((b, i) => {
      const p = pose(i ? J.bande2 : J.bande1, t);
      if (!p) return;
      const bas = bandes[1], pied = bas.y + bas.h / 2 - M + 12, [g, r] = [0, L].map((x) => Math.min(0, bordH(x) - pied)), x = L / 2 + v(p.x), y = b.y + v(p.y) + (g + r) / 2;
      const f = (u: Dessin) => { c.save(); c.translate(x, y); c.rotate((b.pente * V.pente + (p.r ?? 0)) * RAD + Math.atan2(r - g, L)); c.scale(p.e ?? 1, p.e ?? 1); c.drawImage(u, -L / 2 - M, -b.h / 2, large, b.h); c.restore(); };
      avecOmbre(b.o, p.ombre, f); f(b.t);
    });
    const derriere = t >= J.grand.passe, visible = t >= J.feuille.poses[0][0];
    // La déchirure ne devance jamais la page qui se découvre : rien de vide sous la photo.
    const libre = (F.cy + F.h / 2 - Math.max(bordH(F.cx - F.w / 2), bordH(F.cx + F.w / 2))) / F.h, coupe = Math.min(Math.max(lirePiste(J.feuille.coupe, t), 0), Math.max(0, libre));
    let decouvre = sortie;
    if (derriere) { decouvre = grand(t, sortie); if (sorti && dessus) { // posé sur la photo, il ne se voit que sous la déchirure : rien de lui ne dépasse à côté de la feuille
        c.save();
        if (coupe < 1) { c.translate(F.cx, F.cy); c.rotate(F.angle * RAD); c.beginPath(); c.rect(-2 * L, F.h / 2 + Q.deborde - coupe * (F.h + Q.deborde + 6), 4 * L, 4 * H); c.clip(); c.rotate(-F.angle * RAD); c.translate(-F.cx, -F.cy); }
        petit(t); c.restore();
      }
    } // si l'on quitte, la page a déjà rendu le sien
    if (!sortie) { let e: string | null = null; for (const [q, z] of J.eclats) if (q <= t + 1) e = z; if (e) eclats(e); }
    if (visible) {
      const q = choit(t), pris = V.large ? lirePiste(J.feuille.penche, t) : 0;
      laFeuille({ ...q, r: q.r + pris, y: q.y + (Math.sin(pris * RAD) * F.w) / 2 }, coupe + decouvre * 1.06, lirePiste(J.feuille.coin, t)); // `penche` : tenue par un bord, elle pique de l'autre, et se redresse au contact
    }
    if (!derriere) grand(t, sortie);
  }
  let ici = 0;
  return {
    duree: J.duree, rendue: J.feuille.coupe[J.feuille.coupe.length - 1][0] as number, contact: J.contact, tenue: J.tenue, sortie: P.temps.quitter,
    imprimer, imprimerTicket,
    dessiner(ms: number) { ici = ms; image(ms, 0); },
    /** La sortie, d'où qu'on en soit : `ms` de 0 à `sortie`. */
    quitter(ms: number) { image(ici, Math.max(0.001, borne(ms / P.temps.quitter))); },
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
