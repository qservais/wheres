// Agrandir une image au toucher : un lien [data-zoom] vers l'image (sa valeur, si elle en a une, décrit l'image agrandie) ouvre une carte centrée (dialog.sheet.pop : entrée, voile, Échap et sortie
// viennent de tokens.css et sheet-exit.ts). [data-zoom-pan] : l'image dépasse l'écran et se déplace au doigt. Sans JS, le lien ouvre l'image seule. En capture : avant le routeur, qui suivrait le lien.
import { SPRITE } from '../lib/sprite';

let dlg: HTMLDialogElement | undefined;
document.addEventListener('click', (e) => {
  const a = (e.target as Element).closest?.<HTMLAnchorElement>('a[data-zoom]');
  if (!a || e.button || e.metaKey || e.ctrlKey || e.shiftKey) return; // nouvel onglet demandé : le lien reste un lien
  e.preventDefault();
  e.stopImmediatePropagation();
  if (!dlg) {
    dlg = document.createElement('dialog');
    dlg.className = 'zoom sheet pop';
    dlg.innerHTML = `<form method="dialog"><button type="submit" class="zoom-close" aria-label="Fermer"><svg class="icon" width="24" height="24" aria-hidden="true" focusable="false"><use href="${SPRITE}#wc-close"/></svg></button></form><div class="zoom-box"><img alt="" decoding="async" /></div>`;
    // Toucher l'image la range aussi, par le même chemin que la croix (sortie animée).
    dlg.querySelector('img')!.addEventListener('click', () => dlg!.querySelector('form')!.requestSubmit());
    document.body.appendChild(dlg);
  }
  const img = dlg.querySelector('img')!, small = a.querySelector('img');
  img.src = a.href;
  img.alt = a.dataset.zoom || small?.alt || '';
  dlg.setAttribute('aria-label', img.alt || 'Image en grand');
  // Image déjà pleine largeur sur un téléphone (carte illustrée) : agrandie au-delà de l'écran, elle se déplace au doigt dans la carte.
  dlg.classList.toggle('pan', 'zoomPan' in a.dataset);
  dlg.showModal();
  // Ouverte au milieu de l'image ; une image pas encore chargée n'a pas de largeur, on recentre à son arrivée.
  const box = dlg.querySelector('.zoom-box')!, center = () => box.scrollTo((box.scrollWidth - box.clientWidth) / 2, 0);
  center();
  if (!img.complete) img.addEventListener('load', center, { once: true });
}, true);
