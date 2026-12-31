import { describe, expect, it } from 'vitest';
import { ENTREE, FLANERIE, GESTES, horloge, PATIENCE } from '../../src/scripts/intro';
import logo from '../../public/motion/intro/logo.json';
import poses from '../../public/motion/intro/poses.json';
import { courbe, places, pose, tramer, type Mesure, type Partition } from '../../src/scripts/intro-scene';

const P = poses as unknown as Partition;
const GRAINS = Object.keys(import.meta.glob('../../public/motion/intro/grain/*.webp')).map((f) => f.split('/').pop());
const tel: Mesure = { largeur: 390, hauteur: 844, photo: { cx: 195, cy: 388, w: 364, h: 364, angle: -1.2, bord: 6, focal: [0.5, 0.5] }, grain: { x: 260, y: 467, taille: 121 } };

describe('la partition, partagée avec l’app iPhone', () => {
  it('tient dans les durées décidées : 0,8 à 1 s au quotidien, environ 2 s la première fois, sortie en 150 ms', () => {
    expect(P.temps.duree).toBeGreaterThanOrEqual(800);
    expect(P.temps.duree).toBeLessThanOrEqual(1000);
    expect(P.temps.duree + P.temps.premiere.insere + P.temps.premiere.relais.plus).toBe(2000);
    expect(P.temps.quitter).toBe(150);
    expect(P.temps.tenue).toBeLessThan(P.temps.contact);
  });
  it('chaque une a son geste, et tous ses grains existent et sont chargés', () => {
    for (const { geste, grains } of Object.values(GESTES)) {
      const g = P.gestes[geste];
      expect(new Set(grains)).toEqual(new Set([g.grand]));
    }
    const nommes = [...P.pistes.grand.entree, ...P.pistes.grand.coup, ...P.premiere, ...P.attente.poses].flatMap(([, p]) => p?.d ?? []);
    for (const n of nommes) expect([...ENTREE, ...FLANERIE]).toContain(n);
    for (const n of [...ENTREE, ...FLANERIE, ...Object.values(GESTES).flatMap((g) => g.grains)]) expect(GRAINS).toContain(`${n}.webp`);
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
  it('le grand grain est entièrement caché avant de disparaître, et la photo ne se déchire qu’après', () => {
    const geste = P.pistes.grand.geste, dernier = geste.at(-2)!, parti = geste.at(-1)!;
    expect(dernier[1]!.vers).toBe(1);
    expect(parti[1]).toBeNull();
    expect(P.pistes.feuille.bord[0]).toEqual([parti[0], 0]);
    const vers = geste.flatMap(([, p]) => p?.vers ?? []);
    expect(vers).toEqual([...vers].sort((a, b) => a - b));
    const r = Math.abs(dernier[1]!.r ?? pose(geste, dernier[0])!.r!), rad = (a: number) => (a * Math.PI) / 180, demi = (D: number, a: number) => D * (Math.cos(rad(a)) + Math.sin(rad(a)));
    for (const [largeur, hauteur] of [[320, 568], [390, 844], [430, 932], [1280, 800]]) for (const h of [130, 205, 260, 364]) for (const angle of [-2, 1.5]) for (const gx of [60, 0.8 * largeur]) {
      const w = Math.min(364, largeur - 26), V = places(P, { ...tel, largeur, hauteur, photo: { ...tel.photo, cx: largeur / 2, cy: 160 + h / 2, w, h, angle }, grain: { x: gx, y: 100, taille: 95 } });
      const boite = demi((V.S2 / P.dessins.petitCase) * P.dessins.case * 0.5, r), biais = Math.tan(rad(Math.abs(angle) + 1)) * boite;
      expect(V.y2 + boite + biais).toBeLessThanOrEqual(V.bas + P.papiers.feuille.deborde);
      expect(V.y2 - boite - biais).toBeGreaterThanOrEqual(V.py - h / 2 - 2);
      expect(Math.abs(V.x2 - V.px) + boite).toBeLessThanOrEqual(w / 2 + 8);
      expect(V.S2).toBeGreaterThan(80);
    }
  });
});

describe('lire une piste', () => {
  it('une pose hérite de la précédente, tient jusqu’à la suivante, et `null` retire la pièce', () => {
    const piste: Parameters<typeof pose>[0] = [[100, { d: 'a', r: 3 }], [200, { r: 5 }], [300, null]];
    expect(pose(piste, 50)).toBeNull();
    expect(pose(piste, 199)).toEqual({ d: 'a', r: 5 }); // à une milliseconde près : une image d'avance vaut mieux qu'une de retard
    expect(pose(piste, 150)).toEqual({ d: 'a', r: 3 });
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
