import { afterEach, describe, expect, it } from 'vitest';
import { MOTIONS, mountPageMotion, playMascot, pose } from '../../src/scripts/page-motion';
import { GESTE, image } from '../../src/scripts/grain/lecteur';
import type { NomGeste } from '../../src/scripts/grain/gestes';

// Le grain : ses gestes (src/scripts/grain), puis leur lecture dans une page (chargement, progression, repos, mouvement réduit, arrêt).
// Lu à la transformation par Vite (le test tourne dans workerd, sans node:fs).
const files = import.meta.glob('/public/motion/grain/*.svg', { query: '?raw', import: 'default', eager: true }) as Record<string, string>;
const nombres = (d: string) => (d.match(/-?(?:\d*\.)?\d+/g) ?? []).map(Number);
const encre = (nom: NomGeste, t: number) => image(nom, t).map(([d, c]) => c + d).join();

describe('les gestes du grain', () => {
  for (const nom of MOTIONS) {
    it(nom, () => {
      const { duree, accent } = GESTE[nom];
      expect(accent).toBeGreaterThan(0); expect(accent).toBeLessThan(duree);
      let avant = image(nom, 0);
      for (let t = 0; t <= duree; t += 25) {
        const f = image(nom, t);
        for (const [d] of f) {
          expect(d, `${nom} à ${t} ms`).toMatch(/^[MLCZ\d\s.-]+$/); // ni NaN, ni exposant
          expect(nombres(d).every((n) => n > -60 && n < 316), `${nom} à ${t} ms sort de sa place`).toBe(true);
        }
        avant = f;
      }
      expect(encre(nom, duree)).toBe(encre(nom, duree + 500)); // après la fin, il ne bouge plus
      expect(avant.length).toBeGreaterThan(4);
      for (const papier of [false, true]) {
        const svg = files[`/public${pose(nom, papier)}`];
        expect(svg, `${nom} : relancer scripts/grain-export.ts`).toBeTypeOf('string');
        // Sûr dans background-image, y compris Safari iOS (les <pattern> y sortent en noir).
        expect(svg).not.toMatch(/<script|<pattern|<foreignObject|<image|\son[a-z]+\s*=|href\s*=\s*["']?(https?:|data:|\/\/)/i);
        // La pose fixe est la dernière image du geste : rien ne saute quand il finit.
        const traits = [...svg.matchAll(/ d="([^"]+)" fill="(#\w+)"\/>/g)].slice(0), fin = image(nom, duree);
        expect(traits.map((m) => m[2])).toEqual(fin.map(([, c]) => c));
        fin.forEach(([d], i) => { const a = nombres(traits[i][1]), b = nombres(d); expect(a).toHaveLength(b.length); expect(a.every((v, j) => Math.abs(v - b[j]) < .11)).toBe(true); });
      }
    });
  }
  it('les gestes d’une page partent de leur pose et y reviennent', () => {
    for (const nom of ['lookout', 'hat-tip', 'wave', 'celebrate', 'orient', 'waiting', 'walk', 'sip', 'latte'] as const) {
      const a = image(nom, 0), b = image(nom, GESTE[nom].duree);
      expect(a.map(([, c]) => c), nom).toEqual(b.map(([, c]) => c));
      const ecart = a.map(([d], i) => { const p = nombres(d), q = nombres(b[i][0]); return Math.max(...p.map((v, j) => Math.abs(v - q[j]))); });
      expect(Math.max(...ecart), nom).toBeLessThan(1);
    }
  });
  it('le tampon : page vierge jusqu’au contact, encre au contact', () => {
    const rouge = (t: number) => image('stamp', t).length;
    expect(rouge(440)).toBeGreaterThan(rouge(439));
  });
});

// Lecteur : DOM minimal simulé (comme le test du kit).
describe('lecture', () => {
  const frames = new Map<number, FrameRequestCallback>();
  let id = 0, reduce = false, onIO: IntersectionObserverCallback = () => {};
  const g = globalThis as any;
  const noeud = () => { const attrs = new Map<string, string>(), enfants: any[] = []; return { attrs, children: enfants, style: {}, setAttribute: (k: string, v: string) => attrs.set(k, v), removeAttribute: (k: string) => attrs.delete(k), getAttribute: (k: string) => attrs.get(k) ?? null, appendChild: (n: any) => (enfants.push(n), n), insertBefore: (n: any) => (enfants.unshift(n), n) }; };
  g.matchMedia = () => ({ get matches() { return reduce; }, addEventListener() {}, removeEventListener() {} });
  g.window = globalThis;
  g.document = { hidden: false, documentElement: { dataset: {} }, createElementNS: noeud, addEventListener() {}, removeEventListener() {} };
  g.IntersectionObserver = class { constructor(cb: IntersectionObserverCallback) { onIO = cb; } observe() {} unobserve() {} disconnect() {} };
  g.requestAnimationFrame = (cb: FrameRequestCallback) => (frames.set(++id, cb), id);
  g.cancelAnimationFrame = (i: number) => frames.delete(i);
  const run = (t: number) => { const all = [...frames.values()]; frames.clear(); all.forEach((cb) => cb(t)); };

  const tick = async () => { for (let i = 0; i < 20 && !frames.size; i++) await new Promise((r) => setTimeout(r, 5)); };

  function mascot(name: string) {
    const listeners: ((e: Event) => void)[] = [], svg: any[] = [];
    const el: any = {
      dataset: { wcMascot: name, wcTrigger: 'manual' }, isConnected: true, getClientRects: () => [1], closest: () => el, appendChild: (n: any) => (svg.push(n), n),
      dispatchEvent: (e: Event) => { Object.defineProperty(e, 'target', { value: el }); listeners.forEach((l) => l(e)); return true; },
    };
    const root: any = { querySelectorAll: (s: string) => (s === '[data-wc-mascot]' ? [el] : []), addEventListener: (_: string, l: any) => listeners.push(l), removeEventListener() {} };
    const motion = mountPageMotion(root);
    onIO([{ target: el, isIntersecting: true, intersectionRatio: 1 } as any], {} as any);
    const dessin = () => { const plat = (n: any): any[] => [n, ...n.children.flatMap(plat)]; return svg.flatMap(plat).map((n) => n.attrs.get('d')).filter(Boolean); };
    return { el, svg, motion, dessin };
  }
  const fin = (nom: NomGeste) => image(nom, GESTE[nom].duree).map(([d]) => d);
  afterEach(() => { frames.clear(); reduce = false; g.document.hidden = false; });

  it('dessine au premier geste, avance, puis reste sur sa pose', async () => {
    const { el, svg, motion, dessin } = mascot('stamp');
    expect(svg).toHaveLength(0); // pose fixe posée par Mascot.astro, rien de chargé
    playMascot(el); await tick();
    expect(svg).toHaveLength(1);
    expect('wcJoue' in el.dataset).toBe(true);
    run(1000); run(1300);
    expect(dessin()).toEqual(image('stamp', 300).map(([d]) => d));
    run(1000 + GESTE.stamp.duree);
    expect(dessin()).toEqual(fin('stamp'));
    expect(frames.size).toBe(0);
    playMascot(el); await tick();
    expect(svg).toHaveLength(1); // la même feuille resert
    motion.destroy();
  });
  it('interrompu (onglet masqué, départ) : tout de suite sur sa pose, plus rien ne tourne', async () => {
    const { el, motion, dessin } = mascot('celebrate');
    playMascot(el); await tick(); run(1000); run(1200);
    g.document.hidden = true; run(1216);
    expect(dessin()).toEqual(fin('celebrate'));
    expect(frames.size).toBe(0);
    g.document.hidden = false; playMascot(el); await tick(); run(2000); run(2200); motion.destroy();
    expect(dessin()).toEqual(fin('celebrate'));
    expect(frames.size).toBe(0);
  });
  it('rien sous prefers-reduced-motion, rien après destroy', async () => {
    reduce = true;
    const a = mascot('wave'); playMascot(a.el); await tick();
    expect(a.svg).toHaveLength(0);
    reduce = false; a.motion.destroy(); playMascot(a.el); await tick();
    expect(frames.size).toBe(0);
  });
});
