import { afterEach, beforeEach, describe, expect, it } from 'vitest';
import { DURATIONS, EXIT_START, mount, sampleStamp, sampleWalk, type IntroAssets, type IntroMode } from '../../src/scripts/intro';

// Double DOM / Web Animations minimal (comme tests/timeline.cjs du kit V2) : vérifie la structure et le cycle de vie, pas le rendu.
type Anim = { target: FakeEl; frames: Keyframe[]; opts: KeyframeAnimationOptions; currentTime: number; canceled?: boolean; pause(): void; cancel(): void };
let anims: Anim[] = [];
const listeners = new Set<string>();
class FakeEl {
  className = ''; tagName: string; children: FakeEl[] = []; parent: FakeEl | null = null;
  style: Record<string, string> = {}; dataset: Record<string, string> = {}; attrs: Record<string, string> = {};
  handlers: Record<string, (e: unknown) => void> = {}; tabIndex = 0; type = ''; textContent = '';
  src = ''; alt = ''; draggable = true; decoding = '';
  constructor(tag: string) { this.tagName = tag; }
  set innerHTML(s: string) { this.children = []; for (const m of s.matchAll(/class="([^"]+)"/g)) { const x = new FakeEl('div'); x.className = m[1]; this.appendChild(x); } }
  appendChild(x: FakeEl) { this.children.push(x); x.parent = this; return x; }
  remove() { if (this.parent) { this.parent.children = this.parent.children.filter((c) => c !== this); this.parent = null; } }
  setAttribute(k: string, v: string) { this.attrs[k] = v; }
  addEventListener(k: string, fn: (e: unknown) => void) { this.handlers[k] = fn; }
  querySelectorAll(sel: string): FakeEl[] { const k = sel.slice(1); return this.children.flatMap((c) => [...(c.className.split(' ').includes(k) ? [c] : []), ...c.querySelectorAll(sel)]); }
  querySelector(sel: string) { return this.querySelectorAll(sel)[0] ?? null; }
  animate(frames: Keyframe[], opts: KeyframeAnimationOptions) { const a: Anim = { target: this, frames, opts, currentTime: 0, pause() {}, cancel() { this.canceled = true; } }; anims.push(a); return a; }
}
const g = globalThis as Record<string, unknown>;
const saved: Record<string, unknown> = {};
const stubs: Record<string, unknown> = {
  document: { documentElement: { dataset: {} }, createElement: (t: string) => new FakeEl(t), hidden: false, addEventListener: (k: string) => listeners.add(`d:${k}`), removeEventListener: (k: string) => listeners.delete(`d:${k}`) },
  Element: FakeEl, matchMedia: () => ({ matches: false }),
  requestAnimationFrame: () => 1, cancelAnimationFrame: () => {},
  addEventListener: (k: string) => listeners.add(`w:${k}`), removeEventListener: (k: string) => listeners.delete(`w:${k}`),
  window: { setTimeout: () => 1 },
};
beforeEach(() => { for (const k of Object.keys(stubs)) { saved[k] = g[k]; g[k] = stubs[k]; } anims = []; listeners.clear(); });
afterEach(() => { for (const k of Object.keys(stubs)) g[k] = saved[k]; });

const assets: IntroAssets = { walk: 'w.svg', stamp: 's.svg', logo: 'l.svg', mark: 'm.svg', blueMark: 'b.svg', firstsip: '1.svg', traveller: '2.svg', coffee: '3.svg', pepites: '4.svg', tampon: 't.svg' };
const labels = { intro: 'i', discovery: 'd', tagline: 't', back: 'b', skip: 'Passer' };
const start = (mode: IntroMode, onFinish?: (r: string) => void) => {
  const host = new FakeEl('host');
  const ctl = mount(host as unknown as Element, { mode, assets, labels, onFinish, autoplay: false })!;
  const root = host.children[0];
  return { host, ctl, root, skip: root.querySelector('.wc-intro__skip')! };
};

describe('intro : une seule sortie', () => {
  for (const mode of ['first', 'return', 'special'] as IntroMode[]) {
    it(`${mode} : le wrapper racine est le seul à partir, « Passer » part avec lui`, () => {
      const { host, ctl, root, skip } = start(mode);
      expect(skip.parent).toBe(root);
      const exits = anims.filter((a) => a.frames.some((f) => f.transform === 'translateY(-105%)'));
      expect(exits).toHaveLength(1);
      expect(exits[0].target).toBe(root);
      expect(exits[0].opts.delay).toBe(EXIT_START[mode]);
      expect(Number(exits[0].opts.delay) + Number(exits[0].opts.duration)).toBe(DURATIONS[mode]);
      ctl.seek(EXIT_START[mode] - 1);
      expect([skip.tabIndex, root.style.pointerEvents]).toEqual([0, '']);
      ctl.seek(EXIT_START[mode] + 1);
      expect([skip.tabIndex, root.style.pointerEvents]).toEqual([-1, 'none']);
      ctl.finish('skipped');
      expect(host.children).toHaveLength(0);
      expect(anims.every((a) => a.canceled)).toBe(true);
    });
  }

  it('« Passer » retire tout et nettoie les écouteurs', () => {
    const done: string[] = [];
    const { host, skip } = start('first', (r) => done.push(r));
    expect(listeners.size).toBeGreaterThan(0);
    skip.handlers.click({});
    expect(done).toEqual(['skipped']);
    expect(host.children).toHaveLength(0);
    expect(listeners.size).toBe(0);
  });

  it('le grain n’a aucune animation propre : seules ses poses le déplacent', () => {
    const { root } = start('first');
    const walk = root.querySelector('.wc-intro__walk')!;
    expect(anims.some((a) => a.target === walk)).toBe(false);
    expect(walk.style.backgroundImage).toContain('w.svg');
  });
});

describe('intro : marche et tampon', () => {
  it('deux cycles de 8 poses à 16 i/s, 12 unités par pas, puis arrêt', () => {
    for (let i = 0; i < 16; i++) {
      const p = sampleWalk(i * 62.5, 'first');
      expect(p.frame).toBe(i % 8);
      expect(p.xPercent).toBeCloseTo(((i - 16) * 12 / 256) * 100);
    }
    expect(sampleWalk(1000).frame).toBe(0);
    expect(sampleWalk(1062.5)).toMatchObject({ frame: 8, xPercent: 0 });
  });
  it('jamais de recul (pas de moonwalk)', () => {
    for (const mode of ['first', 'special'] as IntroMode[]) {
      let prev = -Infinity;
      for (let t = 0; t <= DURATIONS[mode]; t += 5) { const x = sampleWalk(t, mode).xPercent; expect(x).toBeGreaterThanOrEqual(prev); prev = x; }
    }
  });
  it('version spéciale : un cycle à 70 ms par pose', () => {
    expect(sampleWalk(7 * 70, 'special').frame).toBe(7);
    expect(sampleWalk(9 * 70, 'special').frame).toBe(8);
  });
  it('tampon : monte, descend, rebond, contact ; « Tamponné ! » au contact', () => {
    expect([0, 160, 225, 315, 380].map(sampleStamp)).toEqual([0, 1, 2, 3, 2]);
    start('return');
    const seal = anims.find((a) => (a.target as FakeEl).className.includes('wc-intro__seal'))!;
    expect(seal.opts.delay).toBe(315);
  });
});
