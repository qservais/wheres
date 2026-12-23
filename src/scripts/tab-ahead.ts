// Onglets préparés d'avance, pour Safari et l'app iPhone : WebKit ne prérend rien (Speculation Rules de Base.astro) et changer d'onglet y est
// un vrai chargement de page, 170 à 580 ms d'écran figé même quand tout est en cache.
// 1. Au calme, chaque onglet est lu une fois et gardé en mémoire (et dans le cache du navigateur : le middleware l'y autorise pour cet en-tête).
// 2. Au toucher, son contenu s'affiche aussitôt dans la page en cours. Ce n'est qu'une image fidèle, sans ses scripts : la vraie page se charge
//    dessous et prend sa place à l'identique.
// Rien de périmé : une action réussie change le cookie wc_rev, la copie n'est plus montrée et les onglets se préparent de nouveau.
export const AHEAD = 'x-wc-ahead';

const TTL = 280_000; // le cache du navigateur les garde 300 s
const SCROLL = 'wc:ahead-y';
const rev = () => /(?:^|; )wc_rev=([^;]*)/.exec(document.cookie)?.[1] ?? '';
const still = () => matchMedia('(prefers-reduced-motion: reduce)').matches;
type Copy = { doc: Document; rev: string; at: number };

export function prepareTabs() {
  if ('prerendering' in document) return; // Chrome prérend. WebKit répond oui à supports('speculationrules') sans rien préparer.
  const copies = new Map<string, Copy>();
  let timer = 0, prepared = '', showing = false;

  const run = async () => {
    const now = prepared = rev();
    const urls = new Set([...document.querySelectorAll<HTMLAnchorElement>('.tab, .mtab')].map((a) => a.pathname).filter((p) => p !== location.pathname));
    for (const u of urls) {
      if (document.hidden || showing) return;
      const res = await fetch(u, { headers: { [AHEAD]: '1' } }).catch(() => null);
      // Un onglet que le serveur refuse de garder (sticker à annoncer) n'est pas montré d'avance non plus.
      if (!res?.ok || !res.headers.get('cache-control')?.includes('max-age')) { copies.delete(u); continue; }
      const doc = new DOMParser().parseFromString(await res.text(), 'text/html');
      // Ses feuilles de style, chargées sans s'appliquer : elles bloqueraient le premier affichage.
      for (const l of doc.querySelectorAll<HTMLLinkElement>('link[rel="stylesheet"]')) {
        const href = l.getAttribute('href')!;
        if (!document.querySelector(`link[rel="stylesheet"][href="${href}"]`)) document.head.appendChild(Object.assign(document.createElement('link'), { rel: 'stylesheet', href, media: 'not all' }));
      }
      // Et ses premières images (les autres sont en loading=lazy) : Safari abandonne celles qui chargent encore quand la navigation part.
      for (const i of [...doc.querySelectorAll<HTMLImageElement>('main img:not([loading="lazy"])')].slice(0, 8)) Object.assign(new Image(), { sizes: i.sizes, srcset: i.srcset, src: i.getAttribute('src') ?? '' });
      copies.set(u, { doc, rev: now, at: Date.now() });
    }
  };
  const later = (ms = 400) => { clearTimeout(timer); timer = window.setTimeout(run, ms); }; // après la page elle-même : ses photos passent d'abord

  /** Met le contenu de la copie à la place du nôtre. Rend de quoi revenir en arrière, ou null si une feuille de style manque encore. */
  const show = (doc: Document) => {
    const links = [...doc.querySelectorAll('link[rel="stylesheet"]')].map((l) => document.querySelector<HTMLLinkElement>(`link[rel="stylesheet"][href="${l.getAttribute('href')}"]`));
    const main = document.querySelector('main'), next = doc.querySelector('main');
    if (!main || !next || links.some((l) => !l?.sheet)) return null;
    const y = scrollY, title = document.title, vt = document.querySelector<HTMLStyleElement>('style[data-vt]'), rule = vt?.textContent ?? '';
    // Par la feuille, jamais par l'attribut media du lien : WebKit la relirait, et la page resterait nue un instant.
    const asleep = links.map((l) => l!.sheet!.media).filter((m) => m.mediaText === 'not all');
    asleep.forEach((m) => { m.mediaText = 'all'; });
    const styles = [...doc.querySelectorAll('head style')].map((s) => document.importNode(s, true));
    styles.forEach((s) => document.head.appendChild(s));
    const fresh = document.importNode(next, true), foot = document.querySelector('body > footer'), nextFoot = doc.querySelector('body > footer');
    const freshFoot = nextFoot && document.importNode(nextFoot, true);
    main.parentNode!.replaceChild(fresh, main);
    foot?.remove();
    if (freshFoot) fresh.parentNode!.insertBefore(freshFoot, fresh.nextSibling);
    document.title = doc.title;
    if (vt) vt.textContent = '@view-transition{navigation:none}'; // la vraie page est identique : rien à animer
    document.documentElement.dataset.ahead = '';
    scrollTo({ top: 0, behavior: 'instant' });
    // Les seuls scripts rejoués : ceux qui se déclarent sans risque (data-ahead).
    fresh.querySelectorAll('script[data-ahead]').forEach((s) => s.parentNode!.replaceChild(Object.assign(document.createElement('script'), { textContent: s.textContent }), s));
    return {
      fresh,
      undo: () => {
        freshFoot?.remove(); fresh.parentNode?.replaceChild(main, fresh); if (foot) main.parentNode?.insertBefore(foot, main.nextSibling);
        styles.forEach((s) => s.remove()); asleep.forEach((m) => { m.mediaText = 'not all'; });
        document.title = title; if (vt) vt.textContent = rule;
        delete document.documentElement.dataset.ahead; showing = false;
        scrollTo({ top: y, behavior: 'instant' });
      },
    };
  };

  document.addEventListener('click', async (e) => {
    const a = (e.target as Element).closest<HTMLAnchorElement>('[data-tabbar] a.tab');
    if (!a || showing || e.defaultPrevented || e.button !== 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
    const copy = copies.get(a.pathname);
    if (!copy || a.search || copy.rev !== rev() || Date.now() - copy.at > TTL) return;
    const shown = show(copy.doc);
    if (!shown) return;
    e.preventDefault();
    showing = true;
    // La page quittée peut être gardée en mémoire pour un retour : elle y retrouve son propre contenu.
    addEventListener('pagehide', () => { try { if (scrollY) sessionStorage.setItem(SCROLL, `${a.pathname} ${scrollY}`); } catch { /* le défilement repart du haut */ } shown.undo(); }, { once: true });
    // Safari fige la page quittée dès que la navigation part : la montée se joue d'abord. Pas de déplacement pour la carte, posée en position fixe.
    if (!still()) await shown.fresh.animate(
      [{ opacity: .4, ...(shown.fresh.querySelector('[data-carte]') ? {} : { translate: '0 10px' }) }, { opacity: 1 }],
      { duration: 160, easing: 'cubic-bezier(.22, 1, .36, 1)' },
    ).finished.catch(() => {});
    else await new Promise((ok) => requestAnimationFrame(() => requestAnimationFrame(ok)));
    location.href = a.href;
  });

  // On a commencé à lire la copie : la vraie page reprend à la même hauteur.
  try {
    const [path, y] = (sessionStorage.getItem(SCROLL) ?? '').split(' ');
    sessionStorage.removeItem(SCROLL);
    if (path === location.pathname) scrollTo({ top: Number(y), behavior: 'instant' });
  } catch { /* stockage refusé */ }

  if (document.readyState === 'complete') later(); else addEventListener('load', () => later(), { once: true });
  addEventListener('pageshow', (e) => { if (e.persisted) later(); });
  document.addEventListener('visibilitychange', () => { if (!document.hidden && [...copies.values()].some((c) => Date.now() - c.at > TTL)) later(); });
  // « J'aime », visite, réglage : dès que le serveur a changé le cookie, on prépare de nouveau.
  try { new PerformanceObserver(() => { if (timer && rev() !== prepared) { prepared = rev(); later(800); } }).observe({ type: 'resource' }); } catch { /* le prochain onglet passera par le serveur */ }
}
