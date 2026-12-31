import { describe, expect, it } from 'vitest';
import { GESTES, horloge, PATIENCE } from '../../src/scripts/intro';
import { BORD } from '../../src/scripts/grain/gestes';
import { GESTE, image } from '../../src/scripts/grain/lecteur';
import logo from '../../public/motion/intro/logo.json';
import poses from '../../public/motion/intro/poses.json';
import { lirePiste } from '../../src/scripts/grain/moteur';
import { courbe, fluide, places, pose, somme, tramer, type Mesure, type Partition } from '../../src/scripts/intro-scene';

const P = poses as unknown as Partition;
const tel: Mesure = { largeur: 390, hauteur: 844, photo: { cx: 195, cy: 388, w: 364, h: 364, angle: -1.2, bord: 6, focal: [0.5, 0.5] }, grain: { x: 260, y: 467, taille: 121 } };

describe('la partition, partagée avec l’app iPhone', () => {
  it('tient dans les durées décidées : 0,8 à 1 s au quotidien, environ 2 s la première fois, sortie en 150 ms', () => {
    expect(P.temps.duree).toBeGreaterThanOrEqual(800);
    expect(P.temps.duree).toBeLessThanOrEqual(1000);
    expect(P.temps.duree + P.temps.premiere.insere + P.temps.premiere.relais.plus).toBe(2000);
    expect(P.temps.quitter).toBe(150);
    expect(P.temps.tenue).toBeLessThan(P.temps.contact);
  });
  it('chaque geste finit exactement sur la pose de la page, et la première ouverture reprend celle de tous les jours', () => {
    expect(new Set(GESTES)).toEqual(new Set(Object.keys(P.gestes)));
    for (const [nom, g] of Object.entries(P.gestes)) {
      expect(g.temps.at(-1), nom).toEqual([P.temps.duree, GESTE[nom as keyof typeof P.gestes].duree]);
      expect(g.temps.every(([t, x], i) => !i || (t > g.temps[i - 1][0] && x > g.temps[i - 1][1])), nom).toBe(true); // le geste avance toujours
    }
    // Après le salut, la partition de tous les jours reprend à la même place, et « la une collée » commence sur le même dessin, au trait près.
    const V = places(P, tel), v = (t: Record<string, number>) => somme(t, V), [t] = P.premiere.poses.at(-1)!, ici = fluide(P.premiere.poses, v)(t), jour = fluide(P.pistes.grand.poses, v)(t - P.temps.premiere.insere);
    for (const k of ['x', 'pieds', 'r', 'e', 'vers'] as const) expect(ici[k], k).toBeCloseTo(jour[k], 1);
    expect(P.premiere.suite[0]).toEqual([P.premiere.relais, 0]);
    expect(P.premiere.temps.at(-1)).toEqual([P.premiere.relais, GESTE['hat-tip'].duree]);
    const n = (d: string) => d.match(/-?(?:\d*\.)?\d+/g)!.map(Number), fin = image('hat-tip', GESTE['hat-tip'].duree), debut = image('paste', 0);
    expect(debut.length).toBe(fin.length);
    for (const [d, c] of debut) expect(fin.some(([e, k]) => k === c && n(e).length === n(d).length && n(e).every((x, i) => Math.abs(x - n(d)[i]) < 0.5)), d.slice(0, 40)).toBe(true); // la casquette finit de se poser : moins d'un demi-point
    for (const b of P.papiers.bandes) expect((logo as Record<string, unknown[]>)[b.mot].length).toBeGreaterThan(0);
  });
  it('les places : le grand grain tient entre le titre et le sol, jamais plus large que l’écran', () => {
    for (const [largeur, hauteur] of [[320, 568], [390, 844], [430, 932], [1280, 800]]) {
      const V = places(P, { ...tel, largeur, hauteur });
      expect(Object.values(V).every(Number.isFinite)).toBe(true);
      expect(V.S).toBeGreaterThan(60);
      expect(V.S).toBeLessThanOrEqual(largeur * 0.85 + 1);
      expect(V.x0 - V.S / 2).toBeGreaterThan(-V.S * 0.1);
    }
  });
  it('la photo tombe à sa suite sans jamais passer sur son visage', () => {
    const q = P.pistes.feuille.tire, visage = (P.dessins.pied - 75) / P.dessins.case; // sous la visière, en part de sa taille : la photo peut prendre le haut du chapeau, jamais ses yeux
    for (const [largeur, hauteur] of [[320, 568], [375, 667], [390, 844], [430, 932]]) for (const h of [130, 260, 364]) {
      const V = places(P, { ...tel, largeur, hauteur, photo: { ...tel.photo, cx: largeur / 2, cy: 160 + h / 2, w: largeur - 26, h, angle: 0 } }), g = fluide(P.pistes.grand.poses, (t) => somme(t, V));
      expect(V.large).toBe(0);
      const { pieds, e } = g(q.a), bas = V.py + V.ph / 2;
      expect(q.tete).toBeGreaterThan(visage); // tant qu'elle tombe, elle s'arrête à ses mains
      expect(q.tete).toBeCloseTo((P.dessins.pied - BORD) / P.dessins.case, 1);
      expect(pieds - visage * V.S * e, `${largeur} ${h}`).toBeGreaterThanOrEqual(bas - 3); // quand elle se colle, il est déjà dessous
    }
  });
  it('posé, il ne décolle jamais : ses pieds ne remontent pas entre son arrivée et son saut derrière la photo', () => {
    const { poses, touche, part, chute } = P.pistes.grand;
    expect(chute.a).toBeLessThan(part); // le papier Miel descend avec ses pieds, puis il saute, sans son trait de sol
    for (const [largeur, hauteur] of [[320, 568], [390, 844], [1280, 800]]) {
      const V = places(P, { ...tel, largeur, hauteur });
      for (const piste of [poses, P.premiere.poses]) {
        const f = fluide(piste, (t) => somme(t, V)), fin = Math.min(chute.a - 75, piste.at(-1)![0]);
        let avant = f(touche + 7).pieds;
        for (let t = touche + 7; t <= (piste === poses ? fin : piste.at(-1)![0]); t += 10) { const { pieds } = f(t); expect(pieds, `${largeur} à ${t}`).toBeGreaterThanOrEqual(avant - 0.5); avant = pieds; }
      }
    }
  });
  it('le grand grain est entièrement caché avant de disparaître, et la photo ne se déchire qu’après', () => {
    const { poses, fin } = P.pistes.grand, [cache] = poses.at(-1)!, D = P.dessins;
    expect(poses.at(-1)![1].vers).toBe(1);
    expect(fin).toBeGreaterThan(cache);
    expect(P.pistes.feuille.bord[0]).toEqual([fin, 0]);
    const finit = P.pistes.grand.temps.at(-1)!;
    expect(finit).toEqual([cache, GESTE.paste.duree]);
    for (const [largeur, hauteur] of [[320, 568], [390, 844], [430, 932], [1280, 800]]) for (const h of [130, 205, 260, 364]) for (const angle of [-2, 1.5]) for (const gx of [60, 0.8 * largeur]) {
      const w = Math.min(364, largeur - 26), V = places(P, { ...tel, largeur, hauteur, photo: { ...tel.photo, cx: largeur > 1000 ? 1010 : largeur / 2, cy: largeur > 1000 ? 480 : 160 + h / 2, w, h: largeur > 1000 ? 364 : h, angle }, grain: { x: largeur > 1000 ? 1100 : gx, y: 100, taille: 95 } });
      const f = fluide(poses, (t) => somme(t, V)), rad = Math.PI / 180, L = V.large ? P.large : P.pistes.grand, sens = V.large && P.large.miroir ? -1 : 1, ici = `${largeur} ${h} ${angle} ${gx}`;
      expect(!!V.large).toBe(largeur > 1000);
      let avant = -1;
      for (let t = 575; t <= cache; t += 10) { const { vers } = f(t); expect(vers).toBeGreaterThanOrEqual(avant); avant = vers; }
      // Le contour du grain à l'instant `t`, vu depuis la photo.
      const contour = (t: number) => {
        const p = f(t), mix = (a: number, b: number) => a + (b - a) * p.vers, S = mix(V.S, V.S2), k = S / D.case, x0 = mix(p.x, V.x2), y0 = mix(p.pieds, V.y2 + (D.pied / D.case - 0.5) * V.S2), c = Math.cos(p.r * rad), q = Math.sin(p.r * rad), C = Math.cos(-angle * rad), Q = Math.sin(-angle * rad);
        const pts = image(L.geste, lirePiste(P.pistes.grand.temps, t), true).flatMap(([d]) => { const n = d.match(/-?(?:\d*\.)?\d+/g)!.map(Number); return Array.from({ length: n.length / 2 }, (_, i) => [sens * (n[2 * i] - 128) * k, (n[2 * i + 1] - D.pied) * k]); });
        const la = pts.map(([x, y]) => [x0 + x * c - y * q - V.px, y0 + x * q + y * c - V.py]).map(([x, y]) => [x * C - y * Q, x * Q + y * C]);
        return { xs: la.map(([x]) => x), ys: la.map(([, y]) => y) };
      };
      for (let t = P.pistes.grand.part; t <= cache; t += 15) { const { xs, ys } = contour(t); if (!V.large) { expect(Math.min(...ys), `${ici} à ${t}`).toBeGreaterThanOrEqual(-V.ph / 2 - 2); expect(Math.min(...xs)).toBeGreaterThan(-V.L / 2); } else expect(Math.max(...xs), `${ici} à ${t}`).toBeLessThanOrEqual(w / 2 + 2); }
      const { xs, ys } = contour(cache);
      expect(Math.max(...ys), ici).toBeLessThanOrEqual(V.ph / 2 + P.papiers.feuille.deborde);
      expect(Math.min(...ys), ici).toBeGreaterThanOrEqual(-V.ph / 2 - 2);
      expect(Math.max(...xs), ici).toBeLessThanOrEqual(w / 2 + 2);
      expect(Math.min(...xs), ici).toBeGreaterThanOrEqual(-w / 2 - 2);
      expect(V.S2).toBeGreaterThan(80);
    }
  });
});

describe('lire une piste', () => {
  it('une pose hérite de la précédente, tient jusqu’à la suivante, et `null` retire la pièce', () => {
    const piste: Parameters<typeof pose>[0] = [[100, { e: 2, r: 3 }], [200, { r: 5 }], [300, null]];
    expect(pose(piste, 50)).toBeNull();
    expect(pose(piste, 199)).toEqual({ e: 2, r: 5 }); // à une milliseconde près : une image d'avance vaut mieux qu'une de retard
    expect(pose(piste, 150)).toEqual({ e: 2, r: 3 });
    expect(pose(piste, 320)).toBeNull();
  });
  it('courbe : de 0 à 1, sans jamais reculer', () => {
    const l = Array.from({ length: 21 }, (_, i) => courbe([0.4, 0, 0.45, 1], i / 20));
    expect(l[0]).toBe(0); expect(l[20]).toBe(1);
    expect(l.every((x, i) => !i || x >= l[i - 1])).toBe(true);
  });
});

describe('l’horloge', () => {
  it('une page prête n’attend jamais', () => {
    const h = horloge(333);
    for (const t of [0, 200, 333, 400, 933]) expect(h(t, true)).toEqual({ ms: t, attente: 0 });
  });
  it('une page en retard : la scène tient sa pose, puis reprend où elle en était', () => {
    const h = horloge(333);
    expect(h(300, false)).toEqual({ ms: 300, attente: 0 });
    expect(h(340, false)).toEqual({ ms: 333, attente: 1 });
    expect(h(640, false)).toEqual({ ms: 333, attente: 300 });
    expect(h(740, true)).toEqual({ ms: 340, attente: 0 });
    expect(h(940, true)).toEqual({ ms: 540, attente: 0 });
    expect(PATIENCE).toBeLessThanOrEqual(1200);
  });
});

it('deux encres : à peu près la même part d’encre pour une photo sombre ou pâle, et rien que deux couleurs aux extrêmes', () => {
  const part = (gris: (i: number) => number) => {
    const n = 96, data = new Uint8ClampedArray(n * n * 4);
    for (let i = 0; i < n * n; i++) data.set([gris(i), gris(i), gris(i), 255], i * 4);
    tramer({ data, width: n, height: n, colorSpace: 'srgb' } as ImageData, P.papiers.feuille.trame, 1, [32, 68, 184], [255, 253, 247]);
    let encre = 0;
    for (let i = 0; i < n * n; i++) encre += (255 - data[i * 4]) / (255 - 32);
    return encre / (n * n);
  };
  const sombre = part((i) => (i * 7919) % 110), pale = part((i) => 120 + ((i * 7919) % 135));
  for (const x of [sombre, pale]) { expect(x).toBeGreaterThan(0.3); expect(x).toBeLessThan(0.72); }
});
