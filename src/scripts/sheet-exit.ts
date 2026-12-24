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

export function mountSheetExit() {
  // Croix, voile et Échap : les trois façons de fermer une fenêtre passent ici.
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
    const r = sheet.getBoundingClientRect(), ghost = sheet.cloneNode(true) as HTMLElement;
    ghost.removeAttribute('popover'); ghost.removeAttribute('id');
    ghost.inert = true; ghost.classList.add('leaving');
    // Sans l'attribut popover, la copie perd la mise en page du navigateur : on fige celle de la feuille ouverte.
    Object.assign(ghost.style, { display: getComputedStyle(sheet).display, left: `${r.left}px`, top: `${r.top}px`, width: `${r.width}px`, height: `${r.height}px` });
    ghost.addEventListener('animationend', () => ghost.remove());
    document.body.appendChild(ghost);
  }, true);
}
