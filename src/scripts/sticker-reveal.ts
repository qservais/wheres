// Révélation d'un sticker obtenu (badge ou achat) : le <dialog> de StickerReveal.astro, rempli depuis son JSON serveur.
// Rien n'est écrit en dur ici : noms, images et woffees viennent de #sticker-meta.
import { playMascot } from './page-motion';

export type RevealItem = { id: string; name: string; img: string; delta: number };
export type RevealMeta = Record<string, Omit<RevealItem, 'id'>>;

/** File dans l'ordre de `ids` ; un id sans entrée exacte prend celle de son genre (`quartier:liege:x` → `quartier`), sinon il est ignoré. */
export function buildQueue(ids: readonly string[], meta: RevealMeta): RevealItem[] {
  return ids.flatMap((id) => {
    const m = meta[id] ?? meta[id.split(':')[0]];
    return m ? [{ id, ...m }] : [];
  });
}

const readMeta = (): RevealMeta => JSON.parse(document.getElementById('sticker-meta')?.textContent || '{}');

/** Raccourci des appelants : ids de badges (ou `shop:<sticker>`) → révélation. */
export const revealBadges = (ids: readonly string[]) => revealStickers(buildQueue(ids, readMeta()));

const PLAQUE_MS = 640; // moment où le sticker touche la page : vibration

export function revealStickers(items: RevealItem[]): Promise<void> {
  const dlg = document.querySelector<HTMLDialogElement>('[data-sticker-reveal]');
  if (!dlg || !items.length) return Promise.resolve();
  const q = <T extends HTMLElement = HTMLElement>(s: string) => dlg.querySelector<T>(s)!;
  const art = q('[data-rv-art]');
  const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
  let i = 0;

  const show = () => {
    const it = items[i];
    art.replaceChildren();
    if (it.img.startsWith('#')) {
      // Badge sans visuel du kit : rendu de repli de BadgeStamp, pré-rendu dans un <template>.
      art.appendChild(document.querySelector<HTMLTemplateElement>(it.img)!.content.cloneNode(true));
    } else {
      art.appendChild(Object.assign(new Image(512, 512), { src: it.img, alt: '', decoding: 'async' }));
    }
    q('[data-rv-name]').textContent = it.name;
    const d = q<HTMLElement>('[data-rv-delta]');
    d.hidden = !it.delta;
    d.textContent = `${it.delta > 0 ? '+' : '−'}${Math.abs(it.delta)} woffees`;
    d.classList.toggle('spend', it.delta < 0);
    q('[data-rv-count]').textContent = items.length > 1 ? `${i + 1} / ${items.length}` : '';
    q<HTMLElement>('[data-rv-skip]').hidden = items.length < 2 || i === items.length - 1;
    q('[data-rv-live]').textContent = `Nouveau sticker : ${it.name}`;
    // Rejouer l'animation : on retire la classe, on force un reflow, on la remet.
    dlg.classList.remove('is-dropping');
    void dlg.offsetWidth;
    if (still) {
      // La règle globale coupe les animations CSS sous mouvement réduit : simple fondu en Web Animations.
      dlg.querySelector('.rv-card')!.animate([{ opacity: 0 }, { opacity: 1 }], { duration: 200, easing: 'ease-out' });
    } else {
      dlg.classList.add('is-dropping');
      // Dans l'app, native.ts annule l'événement et répond par un retour haptique natif ; ailleurs, vibration web.
      setTimeout(() => document.dispatchEvent(new CustomEvent('wc:haptic', { detail: 'sticker', cancelable: true })) && navigator.vibrate?.(30), PLAQUE_MS);
    }
  };

  return new Promise((done) => {
    const next = () => (++i < items.length ? show() : dlg.close());
    const onClick = (e: MouseEvent) => {
      const t = e.target as HTMLElement;
      if (t.closest('[data-rv-skip]')) return dlg.close();
      if (t.closest('a')) return; // « Voir ma planche » : la navigation suit
      if (t.closest('[data-rv-next]') || !t.closest('button')) next(); // toucher n'importe où passe au suivant
    };
    dlg.addEventListener('click', onClick);
    dlg.addEventListener('close', () => {
      dlg.removeEventListener('click', onClick);
      dlg.classList.remove('is-dropping');
      done();
    }, { once: true });
    show();
    dlg.showModal();
    playMascot(dlg.querySelector('[data-rv-mascot]')); // célébration : une fois par obtention réelle, pas à chaque sticker de la file
    q<HTMLElement>('[data-rv-next]').focus();
  });
}

/** Retour sans JS ou redirection (`?timbres=a,b`) : on révèle au chargement, puis le paramètre quitte l'URL. */
export function revealFromUrl(delay = 0) {
  const url = new URL(location.href);
  const ids = (url.searchParams.get('timbres') ?? '').split(',').filter(Boolean);
  if (!ids.length) return;
  url.searchParams.delete('timbres');
  history.replaceState(history.state, '', url.pathname + url.search + url.hash);
  setTimeout(() => revealBadges(ids), delay);
}
