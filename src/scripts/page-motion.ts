// Le grain dans les pages : ses gestes jouent sur place, une fois, dans un SVG redessiné à chaque image (src/scripts/grain).
// Un seul contrôleur par page (monté par Base.astro, détruit au pagehide). Règles du kit :
// rien sous prefers-reduced-motion, rien hors écran ni onglet masqué, un seul geste en mouvement à la fois,
// aucune boucle rAF permanente (une animation s'arrête d'elle-même), aucun écouteur de défilement.
// Sans JS, ou tant qu'il n'a pas bougé, le grain reste sur sa pose fixe (posée en CSS par Mascot.astro, écrite par scripts/grain-export.ts).
import type { NomGeste } from './grain/gestes';

export const MOTIONS = ['photo', 'walk', 'stamp', 'sip', 'hat-tip', 'lookout', 'celebrate', 'orient', 'waiting', 'wave', 'latte'] as const satisfies readonly NomGeste[];
export type MotionName = (typeof MOTIONS)[number];
/** La pose fixe d'un geste ; `papier` : découpée dans son papier, pour une photo ou un aplat. */
export const pose = (m: MotionName, papier = false) => `/motion/grain/${m}${papier ? '-papier' : ''}.svg`;

/** Événement à envoyer depuis une mascotte `data-wc-trigger="manual"` après un vrai succès (réponse serveur, sticker obtenu). */
export const PLAY_EVENT = 'wc:motion';
/** Lecture manuelle : si la mascotte n'est pas encore visible (bloc qui vient d'apparaître, dialog qui s'ouvre), on l'attend ce délai, pas plus. */
const PENDING_MS = 3000;
const IDLE_MS = 15000;
const ACCENT_MS = 700;

export function mountPageMotion(root: Document | HTMLElement = document, idleMs = IDLE_MS) {
  const reduce = matchMedia('(prefers-reduced-motion: reduce)');
  const grains = new Map<HTMLElement, MotionName>();
  const accents = new Set<HTMLElement>();
  const shown = new Set<HTMLElement>();
  const played = new WeakSet<HTMLElement>(); // « enter » et accents : une seule fois par page
  const pending = new Map<HTMLElement, number>(); // lecture manuelle en attente → échéance
  const accentTimers = new Map<HTMLElement, number>();
  let active: { el: HTMLElement; start: number } | null = null;
  let raf = 0, timer = 0, stopped = false;

  const quiet = () => stopped || reduce.matches || document.hidden || 'intro' in document.documentElement.dataset; // l'intro montre le même grain : il ne bouge pas dessous
  const visible = (el: HTMLElement) => shown.has(el) && el.isConnected && el.getClientRects().length > 0;
  let atelier: Promise<typeof import('./grain/lecteur') | null> | undefined; // le moteur du grain : chargé une fois, au premier geste
  const feuilles = new WeakMap<HTMLElement, ReturnType<(typeof import('./grain/lecteur'))['feuille']>>();
  let poser: (() => void) | null = null;

  function cancel() {
    if (raf) cancelAnimationFrame(raf);
    raf = 0; active = null;
    poser?.(); poser = null; // interrompu : tout de suite sur sa pose, jamais arrêté au milieu
  }

  /** Lecture : réservée tout de suite (un seul geste à la fois), démarre quand le moteur est là. */
  function play(el: HTMLElement, force = false) {
    const nom = grains.get(el);
    if (!nom || quiet() || !visible(el) || (active && !force)) return false;
    cancel();
    const run = (active = { el, start: 0 });
    (atelier ??= import('./grain/lecteur').catch(() => ((atelier = undefined), null))).then((a) => {
      if (active !== run) return;
      if (!a || quiet() || !visible(el)) return cancel();
      const { duree } = a.GESTE[nom], f = feuilles.get(el) ?? a.feuille(el, 'wcFond' in el.dataset);
      feuilles.set(el, f);
      f.dessiner(a.image(nom, 0));
      el.dataset.wcJoue = ''; // le SVG prend la place de la pose fixe et la garde (motion.css)
      poser = () => f.dessiner(a.image(nom, duree));
      const tick = (now: number) => {
        if (active !== run) return;
        run.start ||= now;
        const t = now - run.start;
        if (quiet() || !visible(el) || t >= duree) return cancel();
        f.dessiner(a.image(nom, t));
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

  /** Première apparition : « enter » et accents jouent une fois (réessayé si l'onglet était masqué ou un autre geste en cours). */
  function arrive(el: HTMLElement) {
    if (played.has(el) || 'wcVu' in el.dataset) return; // l'introduction vient de jouer ce geste-là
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
      const m = el.dataset.wcMascot as MotionName;
      if (!MOTIONS.includes(m) || grains.has(el)) return;
      grains.set(el, m);
      observer.observe(el);
    });
    root.querySelectorAll<HTMLElement>('[data-wc-motion="accent"]').forEach((el) => {
      if (accents.has(el)) return;
      accents.add(el);
      observer.observe(el);
    });
    for (const el of [...grains.keys(), ...accents]) {
      if (el.isConnected) continue;
      observer.unobserve(el);
      if (active?.el === el) cancel();
      grains.delete(el); accents.delete(el); shown.delete(el); pending.delete(el);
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
    if (!grains.has(el)) refresh();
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
