// Sortie des feuilles dans WebKit : sans la propriété `overlay`, un popover quitte l'écran d'un coup et la sortie de
// [popover].sheet (tokens.css) ne se joue pas. Une copie inerte prend sa place à l'instant de la fermeture et redescend (.sheet.leaving).
export function mountSheetExit() {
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
