import { afterEach, describe, expect, it } from 'vitest';
import { MOTIONS, durationOf, frameFor, framePos, mountPageMotion, playMascot, type Motion } from '../../src/scripts/page-motion';
import manifest from '../../src/scripts/mascot-manifest.json';

// Comme motion/tests/player.test.mjs du kit V8.1 : séquences dans les bornes, repos en fin, fichiers présents,
// marche et tampon identiques à l'intro V2, puis lecture (chargement, progression, repos, mouvement réduit, arrêt).
// Lu à la transformation par Vite (le test tourne dans workerd, sans node:fs).
const files = import.meta.glob(['/public/brand/motion/*.svg', '/public/motion/**/*.svg'], { query: '?raw', import: 'default', eager: true }) as Record<string, string>;
const svg = (url: string) => files[`/public${url}`];
const sha256 = async (s: string) => [...new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(s)))].map((b) => b.toString(16).padStart(2, '0')).join('');

describe('frise des mascottes animées', () => {
  for (const [name, m] of Object.entries(MOTIONS) as [string, Motion][]) {
    it(name, () => {
      expect(m.sequence.every((n) => Number.isInteger(n) && n >= 0 && n < m.frames)).toBe(true);
      expect(m.timing).toHaveLength(m.sequence.length);
      expect(frameFor(m, 0)).toBe(m.sequence[0]);
      expect(frameFor(m, m.timing[0])).toBe(m.sequence[1]);
      expect(frameFor(m, durationOf(m) - 1)).toBe(m.sequence.at(-1));
      expect(frameFor(m, durationOf(m))).toBe(m.rest);
      for (const url of [m.sprite, m.still].filter(Boolean) as string[]) {
        expect(svg(url), url).toBeTypeOf('string');
        // Sûr dans background-image, y compris Safari iOS (les <pattern> y sortent en noir).
        expect(svg(url)).not.toMatch(/<script|<pattern|<foreignObject|<image|\son[a-z]+\s*=|href\s*=\s*["']?(https?:|data:|\/\/)/i);
      }
      expect(svg(m.sprite)).toContain(`viewBox="0 0 ${256 * m.frames} 256"`);
    });
  }
  it('marche : deux cycles de 8 images au plus, puis la 9e (repos)', () => {
    expect(MOTIONS.walk.sequence).toEqual([0, 1, 2, 3, 4, 5, 6, 7, 0, 1, 2, 3, 4, 5, 6, 7]);
    expect(MOTIONS.walk.rest).toBe(8);
  });
  it('tampon : finit sur l’image d’impact', () => {
    expect(MOTIONS.stamp.sequence.at(-1)).toBe(MOTIONS.stamp.rest);
  });
  it('marche et tampon : octet pour octet ceux de l’intro V2', async () => {
    for (const id of ['walk', 'stamp']) {
      const m = manifest.find((e) => e.id === id)!;
      expect(await sha256(svg(m.sprite))).toBe(m.sha256);
    }
  });
});

// Lecteur : DOM minimal simulé (comme le test du kit).
describe('lecture', () => {
  const frames = new Map<number, FrameRequestCallback>();
  let id = 0, reduce = false, onIO: IntersectionObserverCallback = () => {};
  const g = globalThis as any;
  g.matchMedia = () => ({ get matches() { return reduce; }, addEventListener() {}, removeEventListener() {} });
  g.window = globalThis;
  g.document = { hidden: false, documentElement: { dataset: {} }, addEventListener() {}, removeEventListener() {} };
  g.Image = class { onload?: () => void; set src(_: string) { queueMicrotask(() => this.onload?.()); } };
  g.IntersectionObserver = class { constructor(cb: IntersectionObserverCallback) { onIO = cb; } observe() {} unobserve() {} disconnect() {} };
  g.requestAnimationFrame = (cb: FrameRequestCallback) => (frames.set(++id, cb), id);
  g.cancelAnimationFrame = (i: number) => frames.delete(i);
  const run = (t: number) => { const all = [...frames.values()]; frames.clear(); all.forEach((cb) => cb(t)); };
  const tick = () => new Promise((r) => setTimeout(r, 0));

  function mascot(name: string) {
    const style = new Map<string, string>(), listeners: ((e: Event) => void)[] = [];
    const el: any = {
      dataset: { wcMascot: name, wcTrigger: 'manual' }, isConnected: true, getClientRects: () => [1],
      style: { setProperty: (k: string, v: string) => style.set(k, v) }, closest: () => el,
      dispatchEvent: (e: Event) => { Object.defineProperty(e, 'target', { value: el }); listeners.forEach((l) => l(e)); return true; },
    };
    const root: any = { querySelectorAll: (s: string) => (s === '[data-wc-mascot]' ? [el] : []), addEventListener: (_: string, l: any) => listeners.push(l), removeEventListener() {} };
    const motion = mountPageMotion(root);
    onIO([{ target: el, isIntersecting: true, intersectionRatio: 1 } as any], {} as any);
    return { el, style, motion };
  }
  afterEach(() => { frames.clear(); reduce = false; });

  it('charge le sprite au premier geste, avance, puis revient au repos', async () => {
    const { el, style, motion } = mascot('stamp');
    expect(style.has('--wc-sprite')).toBe(false); // pose fixe posée par Mascot.astro, sprite pas encore chargé
    playMascot(el); await tick();
    expect(style.get('--wc-sprite')).toBe(`url(${MOTIONS.stamp.sprite})`);
    run(1000); run(1000 + MOTIONS.stamp.timing[0]);
    expect(style.get('--wc-frame')).toBe(framePos(MOTIONS.stamp, 1));
    run(1000 + durationOf(MOTIONS.stamp));
    expect(style.get('--wc-frame')).toBe(framePos(MOTIONS.stamp, MOTIONS.stamp.rest));
    expect(frames.size).toBe(0);
    motion.destroy();
  });
  it('rien sous prefers-reduced-motion, rien après destroy', async () => {
    reduce = true;
    const a = mascot('wave'); playMascot(a.el); await tick();
    expect(a.style.has('--wc-sprite')).toBe(false);
    reduce = false; a.motion.destroy(); playMascot(a.el); await tick();
    expect(frames.size).toBe(0);
  });
});
