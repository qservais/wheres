// Carnet feuilleté : la page courante se courbe en 3 bandes autour de la reliure (gauche) et suit le doigt.
// Les bandes sont des copies inertes de la page, le temps du geste ; la vraie page ne bouge jamais,
// donc rien ne reste plié si le geste s'arrête. Sans JS, PassportBook reste une pile verticale d'ancres.

const BANDS = 3;
const COMMIT_SHARE = 0.4; // part de la largeur au-delà de laquelle la page tourne au relâchement
const COMMIT_SPEED = 0.5; // px/ms : un geste vif tourne la page même s'il est court
const SLOP = 8; // px avant de décider entre glisser horizontal et défilement vertical

/** Angles relatifs des 3 bandes pour une course p ∈ [0, 1] : la bande intérieure pivote le plus, la courbure culmine à mi-course. */
export function bandAngles(p: number): [number, number, number] {
  const curl = Math.sin(Math.PI * p);
  const total = -180 * p;
  const a2 = -26 * curl, a3 = -16 * curl;
  return [Math.min(0, total - a2 - a3), a2, a3];
}

/** Décision au relâchement : on tourne au-delà de 40 % de course ou à plus de 0,5 px/ms dans le sens du geste. */
export const shouldCommit = (share: number, speed: number) => share > COMMIT_SHARE || speed > COMMIT_SPEED;

export function initPageTurn(root: HTMLElement): () => void {
  const stack = root.querySelector<HTMLElement>('[data-stack]')!;
  const sheets = [...stack.querySelectorAll<HTMLElement>('[data-sheet]')];
  const tabs = [...root.querySelectorAll<HTMLAnchorElement>('[data-tab]')];
  const still = matchMedia('(prefers-reduced-motion: reduce)');
  const ac = new AbortController();
  const on = { signal: ac.signal };
  let cur = 0;
  let busy = false;

  root.classList.add('is-book');

  const show = (i: number) => {
    cur = i;
    sheets.forEach((s, k) => {
      s.classList.toggle('is-current', k === i);
      s.inert = k !== i;
    });
    sheets[i].classList.add('opened'); // les stickers neufs ne se collent qu'une fois leur page ouverte
    tabs.forEach((a, k) => (k === i ? a.setAttribute('aria-current', 'true') : a.removeAttribute('aria-current')));
  };

  // Feuille volante : 3 bandes imbriquées, chacune montre son tiers d'une copie inerte de la page.
  let fly: HTMLElement | null = null;
  let bands: HTMLElement[] = [];
  const buildFly = (sheet: HTMLElement) => {
    const w = sheet.offsetWidth, h = sheet.offsetHeight;
    fly = document.createElement('div');
    fly.className = 'fly';
    fly.setAttribute('aria-hidden', 'true');
    fly.inert = true;
    fly.style.cssText = `width:${w}px;height:${h}px`;
    bands = [];
    let parent: HTMLElement = fly;
    for (let b = 0; b < BANDS; b++) {
      const band = document.createElement('div');
      band.className = 'band';
      band.dataset.band = '';
      band.style.cssText = `width:${w / BANDS}px;height:${h}px;left:${b ? w / BANDS : 0}px`;
      const face = sheet.cloneNode(true) as HTMLElement;
      face.removeAttribute('id');
      face.querySelectorAll('[id]').forEach((n) => n.removeAttribute('id'));
      face.className = `${sheet.className} face is-current`;
      face.style.cssText = `width:${w}px;translate:${(-b * w) / BANDS}px 0`;
      // Fenêtre qui ne montre que le tiers de la page : un clip sur la bande elle-même aplatirait les bandes imbriquées.
      const win = document.createElement('div');
      win.className = 'win';
      win.appendChild(face);
      const back = document.createElement('i');
      back.className = 'back';
      band.appendChild(win);
      band.appendChild(back);
      parent.appendChild(band);
      bands.push(band);
      parent = band;
    }
    stack.appendChild(fly);
  };
  const paint = (p: number) => {
    const a = bandAngles(p);
    let abs = 0;
    bands.forEach((b, k) => {
      abs += a[k];
      b.style.transform = `rotateY(${a[k]}deg)`;
      b.style.setProperty('--shade', (Math.abs(Math.sin((abs * Math.PI) / 180)) * 0.3).toFixed(3)); // le pli s'assombrit
    });
    root.style.setProperty('--turn', p.toFixed(3));
  };
  const dropFly = () => {
    fly?.remove();
    fly = null;
    bands = [];
    root.style.removeProperty('--turn');
    stack.classList.remove('is-turning');
    sheets.forEach((s) => s.classList.remove('is-under', 'is-lifted'));
  };

  /** Prépare un tour de `from` vers `to` (voisines ou non) : la page qui bouge est la plus basse des deux. */
  const begin = (to: number) => {
    const forward = to > cur;
    const moving = sheets[forward ? cur : to];
    const under = sheets[forward ? to : cur];
    stack.classList.add('is-turning');
    under.classList.add('is-under');
    buildFly(moving);
    moving.classList.add('is-lifted');
    return forward;
  };

  let raf = 0;
  const settle = (to: number, forward: boolean, from: number, done: boolean) => {
    // La course restante en ~320 ms, ease-out ; la page finit toujours à plat (0 ou 1).
    const target = forward === done ? 1 : 0;
    const t0 = performance.now(), dur = 320 * Math.abs(target - from) + 60;
    cancelAnimationFrame(raf);
    const step = (now: number) => {
      const k = Math.min(1, (now - t0) / dur);
      paint(from + (target - from) * (1 - (1 - k) ** 3));
      if (k < 1) { raf = requestAnimationFrame(step); return; }
      dropFly();
      if (done) show(to);
      busy = false;
    };
    raf = requestAnimationFrame(step);
  };

  const go = (to: number) => {
    to = Math.max(0, Math.min(sheets.length - 1, to));
    if (to === cur || busy) return;
    if (still.matches) { show(to); return; } // CSS : fondu entre les pages
    busy = true;
    const forward = begin(to);
    paint(forward ? 0 : 1);
    settle(to, forward, forward ? 0 : 1, true);
  };

  // Geste : on ne prend la main qu'une fois le glisser clairement horizontal ; touch-action: pan-y laisse le défilement au navigateur.
  let drag: { id: number; x: number; y: number; on: boolean; to: number; forward: boolean; p: number; lx: number; lt: number; v: number } | null = null;
  let swallowClick = false;
  stack.addEventListener('pointerdown', (e) => {
    if (busy || !e.isPrimary || e.button !== 0) return;
    drag = { id: e.pointerId, x: e.clientX, y: e.clientY, on: false, to: cur, forward: true, p: 0, lx: e.clientX, lt: e.timeStamp, v: 0 };
  }, on);
  stack.addEventListener('pointermove', (e) => {
    if (!drag || e.pointerId !== drag.id) return;
    const dx = e.clientX - drag.x, dy = e.clientY - drag.y;
    if (!drag.on) {
      if (Math.abs(dx) < SLOP && Math.abs(dy) < SLOP) return;
      const to = cur + (dx < 0 ? 1 : -1);
      if (Math.abs(dy) >= Math.abs(dx) || to < 0 || to >= sheets.length) { drag = null; return; }
      drag.on = true;
      drag.to = to;
      stack.setPointerCapture(e.pointerId);
      if (!still.matches) drag.forward = begin(to);
      else drag.forward = to > cur;
    }
    const w = stack.offsetWidth;
    const share = Math.min(1, Math.max(0, (drag.forward ? -dx : dx) / w));
    const dt = e.timeStamp - drag.lt;
    if (dt > 0) drag.v = (drag.forward ? drag.lx - e.clientX : e.clientX - drag.lx) / dt;
    drag.lx = e.clientX;
    drag.lt = e.timeStamp;
    drag.p = drag.forward ? share : 1 - share;
    if (!still.matches) paint(drag.p);
  }, on);
  const end = (e: PointerEvent) => {
    if (!drag || e.pointerId !== drag.id) return;
    const d = drag;
    drag = null;
    if (!d.on) return;
    swallowClick = true;
    setTimeout(() => (swallowClick = false), 0);
    const share = d.forward ? d.p : 1 - d.p;
    // Pointercancel (le navigateur reprend la main) : même règle, jamais de page coincée à mi-pli.
    const done = shouldCommit(share, d.v);
    if (still.matches) { if (done) show(d.to); return; }
    busy = true;
    settle(d.to, d.forward, d.p, done);
  };
  stack.addEventListener('pointerup', end, on);
  stack.addEventListener('pointercancel', end, on);
  stack.addEventListener('click', (e) => { if (swallowClick) { e.preventDefault(); e.stopPropagation(); } }, { capture: true, signal: ac.signal });

  // Intercalaires et liens internes (#stickers, #planche…) : on tourne jusqu'à la page qui contient la cible.
  const indexOf = (hash: string) => {
    const el = hash.length > 1 ? document.getElementById(decodeURIComponent(hash.slice(1))) : null;
    return el ? sheets.findIndex((s) => s.contains(el)) : -1;
  };
  document.addEventListener('click', (e) => {
    const a = (e.target as Element).closest?.<HTMLAnchorElement>('a[href^="#"]');
    if (!a || e.defaultPrevented) return;
    const i = indexOf(a.hash);
    if (i < 0) return;
    e.preventDefault();
    history.replaceState(null, '', a.hash);
    go(i);
    if (root.getBoundingClientRect().top < 0) root.scrollIntoView({ block: 'start', behavior: still.matches ? 'auto' : 'smooth' });
  }, on);
  addEventListener('hashchange', () => { const i = indexOf(location.hash); if (i >= 0) go(i); }, on);
  root.addEventListener('keydown', (e) => {
    if ((e.key !== 'ArrowLeft' && e.key !== 'ArrowRight') || !(e.target as Element).closest('[data-tab]')) return;
    e.preventDefault();
    const to = Math.max(0, Math.min(sheets.length - 1, cur + (e.key === 'ArrowRight' ? 1 : -1)));
    go(to);
    tabs[to].focus();
  }, on);

  show(Math.max(0, indexOf(location.hash))); // lien profond (#historique, #releve) : le carnet s'ouvre à cette page

  return () => {
    ac.abort();
    cancelAnimationFrame(raf);
    dropFly();
    root.classList.remove('is-book');
    sheets.forEach((s) => { s.inert = false; s.classList.remove('is-current'); });
  };
}
