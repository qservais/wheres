// Intro animée Where's Coffee? : moteur du kit motion (Web Animations API), porté en module.
// Ne décide pas quand jouer (voir Intro.astro), ne touche ni stockage, ni données, ni serveur.
export type IntroMode = 'first' | 'return' | 'special';
export type IntroLabels = { intro: string; discovery: string; tagline: string; back: string; skip: string };
export type IntroAssets = {
  explorer: string; success: string; celebrate: string; logo: string; mark: string; blueMark: string;
  firstsip: string; traveller: string; coffee: string; pepites: string; tampon: string;
  /** Sticker de la ville, seulement si la ville réelle est connue ; sinon absent. */
  city?: string;
};
export const DURATIONS: Record<IntroMode, number> = { first: 2700, return: 1100, special: 1900 };

/** Fichiers requis par variante : on ne charge que ceux-là. */
export function assetsFor(mode: IntroMode, a: IntroAssets): string[] {
  if (mode === 'return') return [a.mark, a.success, a.tampon];
  return [mode === 'special' ? a.celebrate : a.explorer, a.blueMark, a.firstsip, a.traveller, a.coffee, a.pepites, a.logo, ...(a.city ? [a.city] : [])];
}

const STAR = '<svg viewBox="0 0 40 40" aria-hidden="true"><path d="M20 0 24 15 40 20 24 24 20 40 15 24 0 20 15 15Z"/></svg>';
const img = (src: string, cls: string) => {
  const i = document.createElement('img');
  i.src = src; i.className = cls; i.alt = ''; i.setAttribute('aria-hidden', 'true'); i.draggable = false; i.decoding = 'sync';
  return i;
};
const el = (tag: string, cls: string) => { const e = document.createElement(tag); e.className = cls; return e; };

function stage(host: Element, mode: IntroMode, a: IntroAssets, labels: IntroLabels) {
  const root = el('div', 'wc-intro');
  root.dataset.mode = mode;
  root.setAttribute('aria-label', labels.intro);
  let scene: HTMLElement | null = null;
  let back: HTMLElement | null = null;
  if (mode !== 'return') {
    scene = el('div', 'wc-intro__stage');
    scene.setAttribute('aria-hidden', 'true');
    scene.innerHTML = '<div class="wc-intro__paper"></div><svg class="wc-intro__route" viewBox="0 0 1000 600" preserveAspectRatio="none"><path class="trail" d="M-40 424 C174 529 223 142 462 303 S742 495 1060 117"/><path class="travel-line" pathLength="1" d="M-40 424 C174 529 223 142 462 303 S742 495 1060 117"/></svg><div class="wc-intro__checker"></div><div class="wc-intro__disc"></div>';
    const marker = el('div', 'wc-intro__marker');
    marker.appendChild(img(a.blueMark, ''));
    scene.appendChild(marker);
    scene.appendChild(img(mode === 'special' ? a.celebrate : a.explorer, 'wc-intro__explorer'));
    const ticket = el('div', 'wc-intro__ticket');
    ticket.textContent = labels.discovery;
    scene.appendChild(ticket);
    [a.firstsip, a.traveller, a.coffee, a.pepites].forEach((src, i) => scene!.appendChild(img(src, `wc-intro__sticker wc-intro__sticker--${['one', 'two', 'three', 'four'][i]}`)));
    for (const p of ['a', 'b']) { const s = el('div', `wc-intro__spark wc-intro__spark--${p}`); s.innerHTML = STAR; scene.appendChild(s); }
    const final = el('div', 'wc-intro__final');
    final.innerHTML = '<div class="wc-intro__stamp-ring"></div>';
    const lock = el('div', 'wc-intro__lockup');
    lock.appendChild(img(a.logo, 'wc-intro__logo'));
    const tag = el('p', 'wc-intro__tagline');
    tag.textContent = labels.tagline;
    lock.appendChild(tag);
    final.appendChild(lock);
    if (a.city) final.appendChild(img(a.city, 'wc-intro__finalsticker'));
    const fs = el('div', 'wc-intro__finalstar'); fs.innerHTML = STAR; final.appendChild(fs);
    scene.appendChild(final);
    root.appendChild(scene);
  } else {
    back = el('div', 'wc-intro__return');
    back.setAttribute('aria-hidden', 'true');
    const wrap = el('div', 'wc-intro__return-layout');
    const book = el('div', 'wc-intro__book');
    book.appendChild(img(a.mark, 'wc-intro__book-mark'));
    wrap.appendChild(book);
    wrap.appendChild(img(a.success, 'wc-intro__check-in'));
    wrap.appendChild(img(a.tampon, 'wc-intro__seal'));
    back.appendChild(wrap);
    const ret = el('p', 'wc-intro__return-text');
    ret.textContent = labels.back;
    back.appendChild(ret);
    root.appendChild(back);
  }
  const skip = el('button', 'wc-intro__skip') as HTMLButtonElement;
  skip.type = 'button';
  skip.textContent = labels.skip;
  root.appendChild(skip);
  host.appendChild(root);
  return { root, scene, back, skip };
}

export type IntroController = { finish: (reason?: string) => void; destroy: () => void; readonly duration: number };

/** Monte et joue l'intro. null = contournement (réduction des animations, API absente). */
export function mount(host: Element, opts: { mode: IntroMode; assets: IntroAssets; labels: IntroLabels; onFinish?: (reason: string) => void }): IntroController | null {
  const { mode } = opts;
  const duration = DURATIONS[mode];
  if (matchMedia('(prefers-reduced-motion: reduce)').matches) { opts.onFinish?.('reduced-motion'); return null; }
  if (typeof Element.prototype.animate !== 'function') { opts.onFinish?.('no-animation-api'); return null; }
  const { root, scene, back, skip } = stage(host, mode, opts.assets, opts.labels);
  const anims: Animation[] = [];
  let disposed = false;
  let raf = 0;
  let timer = 0;
  let current = 0;
  let last: number | null = null;
  const get = (s: string) => root.querySelector<HTMLElement>(s);
  // Un seul temps maître : chaque effet est en pause et positionné à la main (fill both).
  const fx = (target: string | HTMLElement | null, frames: Keyframe[], start: number, end: number, easing = 'cubic-bezier(.2,.8,.2,1)') => {
    const t = typeof target === 'string' ? get(target) : target;
    if (!t) return;
    const an = t.animate(frames, { duration: Math.max(1, end - start), delay: start, fill: 'both', easing });
    an.pause();
    an.currentTime = 0;
    anims.push(an);
  };

  if (mode === 'return') {
    fx('.wc-intro__book', [{ transform: 'translateX(-20%) rotate(-12deg) scale(.8)', opacity: 0 }, { transform: 'translateX(0) rotate(-5deg) scale(1)', opacity: 1 }], 0, 310);
    fx('.wc-intro__check-in', [{ transform: 'translateX(24%) scale(.8)', opacity: 0 }, { transform: 'translateX(0) scale(1)', opacity: 1 }], 0, 350);
    fx('.wc-intro__seal', [{ transform: 'scale(1.9) rotate(-18deg)', opacity: 0 }, { transform: 'scale(.94) rotate(-13deg)', opacity: 1, offset: 0.72 }, { transform: 'scale(1) rotate(-13deg)', opacity: 1 }], 260, 490);
    fx('.wc-intro__return-text', [{ transform: 'translateY(12px)', opacity: 0 }, { transform: 'translateY(0)', opacity: 1 }], 250, 480);
    fx(back, [{ transform: 'translateY(0)' }, { transform: 'translateY(-105%)' }], 780, duration, 'cubic-bezier(.76,0,.24,1)');
  } else {
    const special = mode === 'special';
    const time = (x: number) => Math.round(x * (special ? 0.68 : 1));
    fx('.wc-intro__checker', [{ transform: 'scaleY(0)' }, { transform: 'scaleY(1)' }], 0, time(300));
    fx('.wc-intro__marker', [{ transform: 'scale(.65) rotate(-25deg)', opacity: 0 }, { transform: 'scale(1) rotate(-9deg)', opacity: 1 }], 0, time(340));
    fx('.wc-intro__disc', [{ transform: 'scale(.35)', opacity: 0 }, { transform: 'scale(1.07)', opacity: 1, offset: 0.78 }, { transform: 'scale(1)', opacity: 1 }], time(70), time(600));
    fx('.travel-line', [{ strokeDashoffset: 1 }, { strokeDashoffset: 0 }], 0, time(900), 'linear');
    fx('.wc-intro__explorer', [
      { transform: 'translate(-185%,14%) rotate(-10deg)', opacity: 0 },
      { transform: 'translate(-88%,-8%) rotate(9deg)', opacity: 1, offset: 0.36 },
      { transform: 'translate(-44%,5%) rotate(-7deg)', opacity: 1, offset: 0.62 },
      { transform: 'translate(2%,-5%) rotate(4deg)', opacity: 1, offset: 0.87 },
      { transform: 'translate(0,0) rotate(0)', opacity: 1 },
    ], 0, time(730), 'linear');
    fx('.wc-intro__ticket', [{ transform: 'translateY(10px)', opacity: 0 }, { transform: 'translateY(0)', opacity: 1 }], time(420), time(700));
    root.querySelectorAll<HTMLElement>('.wc-intro__sticker').forEach((e, i) => {
      const off = [[-35, -40], [40, -30], [-30, 45], [40, 40]][i];
      const r = [-13, 13, 10, -11][i];
      const st = time(650 + i * 130);
      fx(e, [
        { transform: `translate(${off[0]}%,${off[1]}%) scale(.25) rotate(${r + 24}deg)`, opacity: 0 },
        { transform: `translate(0,0) scale(1.13) rotate(${r - 4}deg)`, opacity: 1, offset: 0.72 },
        { transform: `translate(0,0) scale(1) rotate(${r}deg)`, opacity: 1 },
      ], st, st + time(285));
    });
    root.querySelectorAll<HTMLElement>('.wc-intro__spark').forEach((e, i) => fx(e, [
      { transform: 'scale(0) rotate(0)', opacity: 0 },
      { transform: 'scale(1.15) rotate(22deg)', opacity: 1, offset: 0.35 },
      { transform: 'scale(.85) rotate(35deg)', opacity: 1 },
    ], time(770 + i * 230), time(1230 + i * 190)));
    // (Corrigé du prototype : `final` y était hors de portée.)
    fx('.wc-intro__final', [{ transform: 'translateY(105%)' }, { transform: 'translateY(0)' }], time(1420), time(1730), 'cubic-bezier(.76,0,.24,1)');
    fx('.wc-intro__stamp-ring', [{ transform: 'scale(1.5)', opacity: 0 }, { transform: 'scale(1)', opacity: 1 }], time(1580), time(1900));
    fx('.wc-intro__lockup', [{ transform: 'scale(1.18) rotate(-6deg)', opacity: 0 }, { transform: 'scale(.98) rotate(-2deg)', opacity: 1, offset: 0.75 }, { transform: 'scale(1) rotate(-2deg)', opacity: 1 }], time(1660), time(1990));
    fx('.wc-intro__finalsticker', [{ transform: 'scale(.3) rotate(25deg)', opacity: 0 }, { transform: 'scale(1.06) rotate(10deg)', opacity: 1, offset: 0.7 }, { transform: 'scale(1) rotate(12deg)', opacity: 1 }], time(1920), time(2200));
    fx('.wc-intro__finalstar', [{ transform: 'scale(.1) rotate(0deg)', opacity: 0 }, { transform: 'scale(1) rotate(25deg)', opacity: 1 }], time(1880), time(2140));
    fx(scene, [{ transform: 'translateY(0)' }, { transform: 'translateY(-105%)' }], special ? 1530 : 2350, duration, 'cubic-bezier(.76,0,.24,1)');
  }

  const apply = (t: number) => {
    current = Math.min(duration, Math.max(0, t));
    for (const an of anims) an.currentTime = current;
  };
  const onKey = (e: KeyboardEvent) => { if (e.key === 'Escape' || e.key === 'Tab') finish('dismissed'); };
  const onHidden = () => { if (document.hidden) finish('hidden'); };
  const onLeave = () => finish('pagehide');
  const onScroll = () => finish('scroll');
  function destroy() {
    if (disposed) return;
    disposed = true;
    cancelAnimationFrame(raf);
    clearTimeout(timer);
    for (const an of anims) an.cancel();
    root.remove();
    document.removeEventListener('keydown', onKey);
    document.removeEventListener('visibilitychange', onHidden);
    removeEventListener('pagehide', onLeave);
    removeEventListener('scroll', onScroll);
  }
  function finish(reason = 'finished') {
    if (disposed) return;
    destroy();
    opts.onFinish?.(reason);
  }
  const tick = (now: number) => {
    if (disposed) return;
    if (last !== null) apply(current + now - last);
    last = now;
    if (current >= duration) { finish(); return; }
    raf = requestAnimationFrame(tick);
  };

  skip.addEventListener('click', () => finish('skipped'));
  root.addEventListener('click', (e) => { if (e.target !== skip) finish('dismissed'); });
  root.addEventListener('wheel', onScroll, { passive: true });
  root.addEventListener('touchmove', onScroll, { passive: true });
  document.addEventListener('keydown', onKey);
  document.addEventListener('visibilitychange', onHidden);
  addEventListener('pagehide', onLeave);
  addEventListener('scroll', onScroll, { passive: true });
  apply(0);
  raf = requestAnimationFrame(tick);
  // Garde-fou : jamais au-delà de la durée prévue, même si les images ou rAF calent.
  timer = window.setTimeout(() => finish('safety-timeout'), duration + 250);
  return { finish, destroy, duration };
}
