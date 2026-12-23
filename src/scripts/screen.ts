// Cycle de vie d'un écran. Le document reste ouvert d'une page à l'autre (src/scripts/router.ts) : un module ne s'exécute qu'une fois,
// c'est donc mount() qui branche chaque nouvel écran, et lui seul. Un écran gardé en mémoire revient tel quel, déjà branché.

type Mounted<T extends HTMLElement> = (el: T, gone: AbortSignal) => void;
const lives = new WeakMap<Element, AbortController>();

/** Branche `fn` sur chaque élément trouvé, maintenant puis à chaque changement d'écran, une seule fois par élément.
 *  `gone` se déclenche quand l'écran est oublié : à passer aux écouteurs de document et de fenêtre, qui lui survivraient. */
export function mount<T extends HTMLElement = HTMLElement>(selector: string, fn: Mounted<T>) {
  const seen = new WeakSet<Element>();
  const run = () => document.querySelectorAll<T>(selector).forEach((el) => {
    if (seen.has(el)) return;
    seen.add(el);
    const screen = el.closest('main') ?? document.body;
    if (!lives.has(screen)) lives.set(screen, new AbortController());
    try { fn(el, lives.get(screen)!.signal); } catch (e) { console.error(selector, e); } // un élément en panne n'empêche pas les suivants
  });
  run();
  document.addEventListener('astro:after-swap', run);
}

/** L'écran ne reviendra pas : ses écouteurs globaux et sa carte sont libérés. */
export const drop = (main: Element) => lives.get(main)?.abort();

/** Va à une page du site, comme si on touchait un lien : le routeur s'en charge s'il est là, le navigateur sinon. */
export function go(href: string) {
  const a = document.createElement('a');
  a.href = href;
  a.hidden = true;
  document.body.appendChild(a);
  a.click();
  a.remove();
}
