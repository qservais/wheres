import { describe, expect, it } from 'vitest';
import { assezDePlace, GESTES } from '../../src/scripts/intro';
import { GESTES as GRAIN, type Geste } from '../../src/scripts/grain/gestes';
import { ABREGE, BORD, COTE, PASSE, PORTE, SAUTE } from '../../src/scripts/grain/gestes';
import { GESTE, image } from '../../src/scripts/grain/lecteur';
import logo from '../../public/motion/intro/logo.json';
import poses from '../../public/motion/intro/poses.json';
import { lirePiste } from '../../src/scripts/grain/moteur';
import { courbe, fluide, places, pose, somme, tramer, type Mesure, type Partition } from '../../src/scripts/intro-scene';

const P = poses as unknown as Partition;
const tel: Mesure = { largeur: 390, hauteur: 844, photo: { cx: 195, cy: 388, w: 364, h: 364, angle: -1.2, bord: 6, focal: [0.5, 0.5] }, grain: { x: 260, y: 467, taille: 121 } };

const ECRANS = [[320, 568], [375, 667], [390, 844], [430, 932], [1280, 800], [1440, 900]];
const JEUX = { premiere: P.premiere, quotidienne: P.quotidienne };
const nombres = (d: string) => d.match(/-?(?:\d*\.)?\d+/g)!.map(Number);
/** Toutes les photos que la page peut poser : du bandeau de 166 points au grand carré, à droite sur un ordinateur. */
const cas = ECRANS.flatMap(([largeur, hauteur]) => (largeur > 1000 ? [[545, 487], [513, 392], [545, 387]] : [[largeur - 26, 166], [largeur - 26, 234], [largeur - 26, Math.min(largeur - 26, Math.round(hauteur * 0.44))]]).flatMap(([w, h]) => [-2.5, 1.5].map((angle) => {
  const m: Mesure = { ...tel, largeur, hauteur, photo: { ...tel.photo, cx: largeur > 1000 ? largeur - 337 : largeur / 2, cy: largeur > 1000 ? 420 : Math.min(178, hauteur * 0.78 - h) + h / 2, w, h, angle }, grain: { x: largeur * 0.66, y: 90, taille: 110 } };
  return { nom: `${largeur} x ${hauteur}, photo ${w} x ${h} à ${angle}°`, m, V: places(P, m) };
})));
/** Le contour du grand grain à l'instant `t` d'un jeu, vu depuis la photo et redressé avec elle. */
function contour(J: Partition['premiere'], V: Record<string, number>, angle: number, t: number) {
  const q = fluide(J.grand.poses, (x) => somme(x, V))(t), k = V.S / P.dessins.case, rad = Math.PI / 180, c = Math.cos(-angle * rad), s = Math.sin(-angle * rad), sens = V.large ? -1 : 1;
  const pts = image(V.large ? J.grand.cote : J.grand.geste, t + J.grand.depart, t >= J.grand.saute).flatMap(([d]) => { const n = nombres(d); return Array.from({ length: n.length / 2 }, (_, i) => [q.x + sens * (n[2 * i] - 128) * k - V.px, q.pieds + (n[2 * i + 1] - P.dessins.pied) * k - V.py]); });
  return pts.map(([x, y]) => [x * c - y * s, x * s + y * c]);
}

describe('la partition, partagée avec l’app iPhone', () => {
  it('tient dans les durées décidées : 2 s au plus la première fois, 1 s au plus ensuite, sortie en 150 ms', () => {
    expect(P.premiere.duree).toBeLessThanOrEqual(2000);
    expect(P.quotidienne.duree).toBeLessThanOrEqual(1000);
    expect(P.temps.quitter).toBe(150);
  });
  it('les deux jeux suivent le geste, jamais accéléré : contact, passage derrière la photo et saut au même instant que le dessin', () => {
    for (const [nom, J] of Object.entries(JEUX)) {
      const court = J === P.quotidienne ? ABREGE : 0, ici = (t: number) => t + J.grand.depart;
      expect(ici(J.contact), nom).toBe(GESTE[J.grand.geste].accent);
      expect(ici(J.grand.passe), nom).toBe(PASSE - court);
      expect(ici(J.grand.saute), nom).toBe(SAUTE - court);
      expect(ici(J.grand.fin), nom).toBeGreaterThanOrEqual(GESTE[J.grand.geste].duree);
      expect(J.feuille.coupe[0][0], nom).toBeGreaterThanOrEqual(J.grand.fin); // la feuille ne se déchire qu'une fois le grand caché
      expect(J.contact - J.tenue).toBeGreaterThan(0);
      // La photo reste dans ses mains : elle descend avec elles, et s'arrête au contact.
      const y = fluide(J.feuille.poses, (x) => somme(x, { S: P.dessins.case, pw: 300, bas: 500 }));
      for (let t = PORTE[0][0]; t <= 760; t += 10) expect(y(t - J.grand.depart).y, `${nom} ${t}`).toBeCloseTo(lirePiste(PORTE, t), 0);
      expect(pose(J.feuille.poses as never, J.contact)).toMatchObject({ r: 0, e: 1, y: { cte: 0 } });
      const portee = Array.from({ length: 21 }, (_, i) => lirePiste(PORTE, 560 + i * 10)); expect(portee.every((v, i) => !i || v >= portee[i - 1])).toBe(true); // il ne la soulève jamais
    }
    expect(P.bord).toEqual({ bas: BORD, cote: COTE });
    expect(Object.keys(P.gestes).sort()).toEqual([...GESTES].sort());
    for (const b of P.papiers.bandes) expect((logo as Record<string, unknown[]>)[b.mot].length).toBeGreaterThan(0);
  });
  it('les places : le grand grain est entier à l’écran, les pieds sur le papier Miel, la photo au bout des mains', () => {
    for (const { nom, V } of cas) {
      expect(Object.values(V).every(Number.isFinite), nom).toBe(true);
      expect(V.S, nom).toBeGreaterThan(120);
      expect(V.pieds, nom).toBeLessThanOrEqual(V.H * 0.97);
      expect(V.sol, nom).toBeLessThan(V.pieds);
      expect(V.x0 - 0.42 * V.S, nom).toBeGreaterThanOrEqual(-1);
      expect(V.large, nom).toBe(+(V.L > 1000));
      if (V.large) expect(V.x0 + ((128 - COTE) / 256) * V.S, nom).toBeCloseTo(V.px - V.pw / 2, 0);
      else expect(V.pieds - ((P.dessins.pied - BORD) / 256) * V.S, nom).toBeCloseTo(V.bas, 0);
    }
  });
  it('pas la place de se tenir sous la photo (très grand texte, écran tourné) : pas d’introduction', () => {
    for (const { nom, m } of cas) expect(assezDePlace(P, m), nom).toBe(true);
    expect(assezDePlace(P, { ...tel, photo: { ...tel.photo, cy: 655 } })).toBe(false);
    expect(assezDePlace(P, { ...tel, largeur: 844, hauteur: 390, photo: { ...tel.photo, cx: 422, cy: 260, w: 560, h: 300 } })).toBe(false);
  });
  it('d’un bloc et à sa taille : rien de lui ne touche la photo quand il passe derrière, et elle le cache en entier avant qu’il disparaisse', () => {
    for (const J of Object.values(JEUX)) for (const { nom, m, V } of cas) {
      const e = fluide(J.grand.poses, (x) => somme(x, V)), { angle } = m.photo;
      for (let t = J.grand.passe; t <= J.grand.fin; t += 20) expect(e(t).e, nom).toBe(1);
      const touche = contour(J, V, angle, J.grand.passe).filter(([x, y]) => (V.large ? x > -V.pw / 2 + 4 : y < V.ph / 2 - 4 && Math.abs(x) < V.pw / 2)); // le bord déchiré déborde de 6 points
      expect(touche.length, `${nom}, au passage`).toBe(0);
      const dehors = contour(J, V, angle, J.grand.fin - 1).filter(([x, y]) => Math.abs(x) > V.pw / 2 + 1.5 || y > V.ph / 2 + P.papiers.feuille.deborde || y < -V.ph / 2 - 1);
      expect(dehors.slice(0, 2), `${nom}, à la fin`).toEqual([]);
      for (let t = J.grand.passe; t < J.grand.fin; t += 15) { // jamais de l'autre côté de la photo
        const pts = contour(J, V, angle, t);
        if (V.large) expect(Math.max(...pts.map(([x]) => x)), `${nom} à ${t}`).toBeLessThanOrEqual(V.pw / 2 + 1); else expect(Math.min(...pts.map(([, y]) => y)), `${nom} à ${t}`).toBeGreaterThanOrEqual(-V.ph / 2 - 1);
      }
    }
  });
  it('tous les jours : le même geste en un seul balayage, identique jusqu’à la pression', () => {
    for (const t of [430, 560, 690, 760, 820]) { const a = image('paste-day', t), b = image('paste', t); expect(a.length).toBe(b.length); a.forEach(([d], i) => nombres(d).forEach((x, k) => expect(Math.abs(x - nombres(b[i][0])[k])).toBeLessThan(1.5))); }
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

it('l’export pour l’iPhone : chaque geste de la feuille sait quitter le sol', async () => {
  const { gestes } = (await import('../../design/grain/gestes.json')).default as unknown as { gestes: Record<string, { images: unknown[]; enLAir?: unknown[] }> };
  for (const [nom, g] of Object.entries(gestes)) if (nom.startsWith('paste')) expect(g.enLAir?.length, nom).toBe(g.images.length);
});

it('l’export pour l’iPhone : là où le dessin change d’un coup, deux instants collés, rien à interpoler', async () => {
  const { gestes } = (await import('../../design/grain/gestes.json')).default as unknown as { gestes: Record<string, { instants: number[]; images: number[][] }> };
  for (const nom of ['paste', 'paste-side', 'paste-day', 'paste-side-day'] as const) {
    const { instants } = gestes[nom], coupes = (GRAIN[nom] as Geste).coupes!;
    expect(instants).toEqual([...instants].sort((a, b) => a - b));
    for (const c of coupes) { const i = instants.indexOf(c); expect(c - instants[i - 1], `${nom} ${c}`).toBeLessThan(0.011); }
  }
});
