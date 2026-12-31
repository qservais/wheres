// Sortie des feuilles dans WebKit : sans la propriété `overlay`, un popover quitte l'écran d'un coup et la sortie de
// [popover].sheet (tokens.css) ne se joue pas. Une copie inerte prend sa place à l'instant de la fermeture et redescend (.sheet.leaving).
/** Ferme une <dialog class="sheet"> après sa sortie animée. */
function leave(d: HTMLDialogElement) {
  if (d.classList.contains('closing')) return;
  const done = () => { d.classList.remove('closing'); d.close(); };
  if (matchMedia('(prefers-reduced-motion: reduce)').matches) return done();
  d.classList.add('closing');
  Promise.all(d.getAnimations().map((a) => a.finished)).then(done, done);
}

/** Une copie inerte de la feuille, à la place qu'elle occupe, qui redescend : la vraie peut disparaître d'un coup. `deja` : sa sortie a commencé il y a tant de ms, la copie la reprend là. */
export function descendre(sheet: HTMLElement, deja = 0) {
  if (deja) Object.assign(sheet.style, { transition: 'none', translate: '0 0' });
  const r = sheet.getBoundingClientRect(), ghost = sheet.cloneNode(true) as HTMLElement;
  ghost.removeAttribute('popover'); ghost.removeAttribute('id');
  ghost.inert = true; ghost.classList.add('leaving');
  // Sans l'attribut popover, la copie perd la mise en page du navigateur : on fige celle de la feuille ouverte.
  // `translate` vidé : une feuille lâchée en cours de glissé est déjà mesurée là où le doigt l'a laissée.
  Object.assign(ghost.style, { transition: '', animationDelay: `${-deja}ms`, display: getComputedStyle(sheet).display, left: `${r.left}px`, top: `${r.top}px`, width: `${r.width}px`, height: `${r.height}px`, translate: '' });
  ghost.addEventListener('animationend', () => ghost.remove());
  document.body.appendChild(ghost);
  if (deja) sheet.style.transition = sheet.style.translate = '';
}

export function mountSheetExit() {
  // Croix, voile et Échap : ces trois façons de fermer une fenêtre passent ici (le glissé vers le bas est plus loin).
  const sheet = (e: Event) => { const d = (e.target as Element).closest?.('dialog.sheet[open]'); return d instanceof HTMLDialogElement ? d : null; };
  const quit = (e: Event) => { const d = sheet(e); if (d) { e.preventDefault(); leave(d); } };
  document.addEventListener('submit', (e) => { if ((e.target as HTMLFormElement).getAttribute('method') === 'dialog') quit(e); }, true);
  document.addEventListener('cancel', quit, true);
  document.addEventListener('click', (e) => {
    const d = sheet(e);
    if (!d || d !== e.target) return;
    const r = d.getBoundingClientRect(); // le voile, pas la marge intérieure de la feuille
    if (e.clientX < r.left || e.clientX > r.right || e.clientY < r.top || e.clientY > r.bottom) leave(d);
  });
  // Le voile d'un popover laisse passer le toucher (règle du navigateur) : fermer la feuille en touchant à côté ouvrait aussi le lien
  // caché dessous, le logo par exemple. Ce toucher-là ne fait que fermer. `detail` à 0 : clavier ou clic d'un script, jamais concernés.
  let veiled = false;
  addEventListener('pointerdown', (e) => { veiled = !!document.querySelector('[popover].sheet:popover-open') && !(e.target as Element).closest?.(':popover-open'); }, true);
  addEventListener('click', (e) => { if (veiled && e.detail) { e.preventDefault(); e.stopImmediatePropagation(); } veiled = false; }, true);
  document.addEventListener('beforetoggle', (e) => { // synchrone : la feuille est encore ouverte, on peut la mesurer
    const sheet = e.target as HTMLElement;
    if ((e as ToggleEvent).newState !== 'closed' || !sheet.matches?.('[popover].sheet')) return;
    if (CSS.supports('overlay: auto') || matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    descendre(sheet);
  }, true);

  // Glisser vers le bas ferme une feuille du bas : elle suit le doigt, puis part (assez loin ou assez vite) ou revient se poser.
  // Événements tactiles, pas pointeurs : le navigateur annule un pointeur dès qu'il croit à un défilement.
  let drag: { el: HTMLElement; x: number; y: number; t: number; dy: number; on: boolean } | null = null;
  addEventListener('touchstart', (e) => {
    if (drag?.on) drag.el.style.translate = drag.el.style.transition = ''; // second doigt, ou fin du toucher jamais arrivée : rien ne reste décalé
    drag = null;
    const el = e.touches.length === 1 ? (e.target as Element).closest?.<HTMLElement>('[popover].sheet:popover-open, dialog.sheet[open]:not(.closing)') : null;
    const r = el?.getBoundingClientRect();
    if (!el || !r || r.bottom < innerHeight - 1 || e.touches[0].clientY < r.top) return; // ni une carte centrée, ni le voile d'une <dialog>
    if ((e.target as Element).closest('textarea, select, input:not([type=checkbox], [type=radio])')) return; // un champ garde son curseur et sa sélection
    for (let n = e.target as HTMLElement | null; n && n !== el.parentElement; n = n.parentElement) if (n.scrollTop > 0) return; // un contenu déroulé remonte d'abord
    drag = { el, x: e.touches[0].clientX, y: e.touches[0].clientY, t: e.timeStamp, dy: 0, on: false };
  }, { passive: true });
  addEventListener('touchmove', (e) => {
    if (!drag) return;
    const dx = e.touches[0].clientX - drag.x, dy = e.touches[0].clientY - drag.y;
    if (!drag.on) {
      if (dy <= 0 || Math.abs(dx) > dy) { drag = null; return; } // vers le haut ou de côté : le défilement garde la main
      drag.on = true;
      drag.el.style.transition = 'none';
    }
    if (e.cancelable) e.preventDefault();
    drag.dy = Math.max(0, dy);
    drag.el.style.translate = `0 ${drag.dy}px`;
  }, { passive: false });
  const drop = (e: TouchEvent) => {
    const d = drag;
    drag = null;
    if (!d?.on) return;
    const { el, dy } = d;
    if (!el.matches(':popover-open, [open]')) { el.style.translate = el.style.transition = ''; return; } // fermée par autre chose entre-temps
    const far = e.type === 'touchend' && (dy > Math.min(140, el.offsetHeight * 0.3) || (dy > 40 && dy / (e.timeStamp - d.t) > 0.6));
    el.style.transition = '';
    if (!far) { // retour : la transition de [popover].sheet s'en charge ; une <dialog> n'en a pas
      el.style.translate = '';
      if (el instanceof HTMLDialogElement && !matchMedia('(prefers-reduced-motion: reduce)').matches) el.animate({ translate: [`0 ${dy}px`, '0 0'] }, { duration: 380, easing: 'cubic-bezier(0.2, 0, 0, 1)' });
    } else if (el instanceof HTMLDialogElement) { // la sortie part d'où le doigt l'a lâchée
      el.addEventListener('close', () => { el.style.translate = ''; }, { once: true });
      leave(el);
    } else {
      el.hidePopover();
      el.style.translate = '';
    }
  };
  addEventListener('touchend', drop);
  addEventListener('touchcancel', drop);
}
