// Petites mascottes et ornements des zones vides (kit motion, déc. 2026, src/motion.js porté en TypeScript).
// Un seul contrôleur par page (monté par Base.astro, détruit au pagehide). Règles du kit :
// rien sous prefers-reduced-motion, rien hors écran ni onglet masqué, un seul sprite en mouvement à la fois,
// aucune boucle rAF permanente (une animation s'arrête d'elle-même), aucun écouteur de défilement.
// Sans JS, la mascotte reste sur sa pose fixe (posée en CSS par Mascot.astro).
import manifest from './mascot-manifest.json';

/** Une séquence : images (256 px côte à côte) jouées dans `sequence`, chacune pendant `timing[i]` ms, puis retour sur `rest`.
 * `still` : pose fixe chargée d'abord ; le sprite n'est chargé qu'à la première lecture (kit V8.1, mascot-player.mjs). */
export type Motion = { sprite: string; still?: string; frames: number; sequence: readonly number[]; timing: readonly number[]; rest: number };

type Entry = (typeof manifest)[number];
/** Kit V8.1 : marche = 8 images de l'intro × 2 cycles max, puis repos (9e) ; tampon = 4 images puis l'impact. */
function fromKit(m: Entry): Motion {
  const sequence = m.id === 'walk' ? [0, 1, 2, 3, 4, 5, 6, 7, 0, 1, 2, 3, 4, 5, 6, 7]
    : [...Array(m.frames).keys(), ...(m.id === 'stamp' ? [m.restFrame] : [])];
  return { sprite: m.sprite, still: m.still, frames: m.frames, sequence, timing: sequence.map((i) => m.timingMs[i]), rest: m.restFrame };
}
const kit = Object.fromEntries(manifest.map((m) => [m.id, fromKit(m)])) as Record<Entry['id'], Motion>;
/** Anciennes séquences sans équivalent V8.1, gardées pour leurs pages (pas de pose fixe : le sprite reste sur l'image 0). */
const legacy = (file: string, step: number): Motion => ({ sprite: `/brand/motion/${file}`, frames: 5, sequence: [0, 1, 2, 3, 4], timing: Array(5).fill(step), rest: 0 });

export const MOTIONS = {
  walk: kit.walk, stamp: kit.stamp, sip: kit.sip, 'hat-tip': kit['hat-tip'], lookout: kit.lookout,
  celebrate: kit.celebrate, orient: kit.orient, waiting: kit.waiting, wave: kit.wave,
  coffee: kit.sip, // ancien nom de la pause café : même geste, version V8.1
  discover: legacy('discover-sprite.svg', 155),
  favorite: legacy('favorite-sprite.svg', 150),
} as const satisfies Record<string, Motion>;
export type MotionName = keyof typeof MOTIONS;

/** Durée totale d'une séquence (ms). */
export const durationOf = (m: Motion) => m.timing.reduce((a, b) => a + b, 0);
/** Image du sprite à l'instant t (ms) ; image de repos une fois la séquence finie. */
export function frameFor(m: Motion, t: number) {
  let end = 0;
  for (let i = 0; i < m.sequence.length; i++) if (t < (end += m.timing[i])) return m.sequence[i];
  return m.rest;
}
/** Position CSS de l'image n dans la bande. */
export const framePos = (m: Motion, n: number) => `${m.frames > 1 ? (n / (m.frames - 1)) * 100 : 0}%`;

/** Événement à envoyer depuis une mascotte `data-wc-trigger="manual"` après un vrai succès (réponse serveur, sticker obtenu). */
export const PLAY_EVENT = 'wc:motion';
/** Lecture manuelle : si la mascotte n'est pas encore visible (bloc qui vient d'apparaître, dialog qui s'ouvre), on l'attend ce délai, pas plus. */
const PENDING_MS = 3000;
const IDLE_MS = 15000;
const ACCENT_MS = 700;

export function mountPageMotion(root: Document | HTMLElement = document, idleMs = IDLE_MS) {
  const reduce = matchMedia('(prefers-reduced-motion: reduce)');
  const sprites = new Map<HTMLElement, Motion>();
  const accents = new Set<HTMLElement>();
  const shown = new Set<HTMLElement>();
  const played = new WeakSet<HTMLElement>(); // « enter » et accents : une seule fois par page
  const pending = new Map<HTMLElement, number>(); // lecture manuelle en attente → échéance
  const accentTimers = new Map<HTMLElement, number>();
  let active: { el: HTMLElement; start: number } | null = null;
  let raf = 0, timer = 0, stopped = false;

  const quiet = () => stopped || reduce.matches || document.hidden || 'intro' in document.documentElement.dataset; // l'intro montre le même grain : il ne bouge pas dessous
  const visible = (el: HTMLElement) => shown.has(el) && el.isConnected && el.getClientRects().length > 0;
  const loads = new Map<string, Promise<boolean>>(); // sprite chargé une fois par page, seulement s'il doit jouer
  const load = (src: string) => loads.get(src) ?? loads.set(src, new Promise<boolean>((ok) => {
    const img = new Image(); img.onload = () => ok(true); img.onerror = () => ok(false); img.src = src;
  })).get(src)!;
  const setFrame = (el: HTMLElement, m: Motion, n: number) => el.style.setProperty('--wc-frame', framePos(m, n));
  // `data-wc-fond` : le papier découpé sous le dessin (scripts/mascot-fonds.mjs) suit la même bande d'images.
  const useSprite = (el: HTMLElement, m: Motion) => { el.style.setProperty('--wc-sprite', `url(${m.sprite})`); el.style.setProperty('--wc-strip', `${m.frames * 100}%`); if (el.dataset.wcFond) el.style.setProperty('--wc-fond', `url(/motion/fonds/${el.dataset.wcFond}.webp)`); };

  function cancel() {
    if (raf) cancelAnimationFrame(raf);
    raf = 0;
    if (active) setFrame(active.el, sprites.get(active.el)!, sprites.get(active.el)!.rest);
    active = null;
  }

  /** Lecture : réservée tout de suite (un seul geste à la fois), démarre quand le sprite est chargé. */
  function play(el: HTMLElement, force = false) {
    const m = sprites.get(el);
    if (!m || quiet() || !visible(el) || (active && !force)) return false;
    cancel();
    const run = (active = { el, start: 0 });
    load(m.sprite).then((ok) => {
      if (active !== run) return;
      if (!ok || quiet() || !visible(el)) return cancel();
      useSprite(el, m);
      const tick = (now: number) => {
        if (active !== run) return;
        run.start ||= now;
        const t = now - run.start;
        if (quiet() || !visible(el) || t >= durationOf(m)) return cancel();
        setFrame(el, m, frameFor(m, t));
        raf = requestAnimationFrame(tick);
      };
      raf = requestAnimationFrame(tick);
    });
    return true;
  }

  function accent(el: HTMLElement) {
    if (quiet() || !visible(el)) return false;
    el.setAttribute('data-wc-playing', '');
    clearTimeout(accentTimers.get(el));
    accentTimers.set(el, window.setTimeout(() => { el.removeAttribute('data-wc-playing'); accentTimers.delete(el); }, ACCENT_MS));
    return true;
  }

  /** Première apparition : « enter » et accents jouent une fois (réessayé si l'onglet était masqué ou un autre sprite en cours). */
  function arrive(el: HTMLElement) {
    if (played.has(el)) return;
    const ok = el.dataset.wcMotion === 'accent' ? accent(el) : el.dataset.wcTrigger === 'enter' && play(el);
    if (ok) played.add(el);
  }

  const observer = new IntersectionObserver((entries) => {
    for (const { target, isIntersecting, intersectionRatio } of entries) {
      const el = target as HTMLElement;
      if (isIntersecting && intersectionRatio >= 0.3) {
        shown.add(el);
        const due = pending.get(el);
        if (due !== undefined) { pending.delete(el); if (performance.now() < due) play(el, true); }
        arrive(el);
      } else {
        shown.delete(el);
        if (active?.el === el) cancel();
        el.removeAttribute('data-wc-playing');
      }
    }
  }, { threshold: [0, 0.3] });

  function idle() {
    clearTimeout(timer);
    timer = 0;
    if (quiet()) return;
    timer = window.setTimeout(() => {
      const pool = [...shown].filter((el) => el.dataset.wcTrigger === 'idle' && visible(el));
      if (pool.length) play(pool[Math.floor(Math.random() * pool.length)]);
      idle();
    }, idleMs);
  }

  /** Enregistre les nœuds présents (à rappeler si la page en ajoute) et oublie ceux qui ont quitté le DOM. */
  function refresh() {
    root.querySelectorAll<HTMLElement>('[data-wc-mascot]').forEach((el) => {
      const m = MOTIONS[el.dataset.wcMascot as MotionName];
      if (!m || sprites.has(el)) return;
      sprites.set(el, m);
      observer.observe(el);
    });
    root.querySelectorAll<HTMLElement>('[data-wc-motion="accent"]').forEach((el) => {
      if (accents.has(el)) return;
      accents.add(el);
      observer.observe(el);
    });
    for (const el of [...sprites.keys(), ...accents]) {
      if (el.isConnected) continue;
      observer.unobserve(el);
      if (active?.el === el) cancel();
      sprites.delete(el); accents.delete(el); shown.delete(el); pending.delete(el);
    }
  }

  function onVisibility() {
    if (quiet()) { cancel(); accents.forEach((el) => el.removeAttribute('data-wc-playing')); }
    else shown.forEach(arrive);
    idle();
  }

  /** Lecture manuelle (vrai succès) : prioritaire sur l'animation en cours ; attend brièvement que la mascotte soit visible. */
  function onPlay(e: Event) {
    const el = (e.target as HTMLElement).closest<HTMLElement>('[data-wc-mascot]');
    if (!el) return;
    if (!sprites.has(el)) refresh();
    if (!play(el, true) && !quiet()) pending.set(el, performance.now() + PENDING_MS);
  }

  function destroy() {
    stopped = true;
    cancel();
    clearTimeout(timer);
    accentTimers.forEach((t, el) => { clearTimeout(t); el.removeAttribute('data-wc-playing'); });
    observer.disconnect();
    document.removeEventListener('visibilitychange', onVisibility);
    document.removeEventListener('wc:intro-end', onVisibility);
    reduce.removeEventListener('change', onVisibility);
    root.removeEventListener(PLAY_EVENT, onPlay);
  }

  document.addEventListener('visibilitychange', onVisibility);
  document.addEventListener('wc:intro-end', onVisibility);
  reduce.addEventListener('change', onVisibility);
  root.addEventListener(PLAY_EVENT, onPlay);
  refresh();
  idle();
  return { play: (el: HTMLElement) => play(el, true), refresh, destroy };
}

/** Raccourci des pages : demande la lecture d'une mascotte manuelle (ignorée sous mouvement réduit). */
export const playMascot = (el: Element | null | undefined) => el?.dispatchEvent(new Event(PLAY_EVENT, { bubbles: true }));
