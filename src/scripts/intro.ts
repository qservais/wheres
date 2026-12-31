// L'introduction « Le grain colle la une » : mesure le vrai Accueil, attend ce qui manque, joue la scène (intro-scene.ts) et rend la page.
// Ne décide pas quand jouer (Intro.astro), ne touche ni stockage ni serveur.
import { pose } from './page-motion';
import { creer, type Geste, type Logo, type Mesure, type Partition } from './intro-scene';

export const BASE = '/motion/intro/';
/** Le geste du petit grain, quand il ressort de derrière la photo, est celui de la page (`data-wc-mascot`) : il finit à sa place. */
export const GESTES: readonly string[] = ['photo', 'latte', 'lookout', 'orient', 'walk', 'celebrate'] satisfies Geste[];
/** Page pas prête : le grain tient sa pose et respire, au plus ce temps. */
export const PATIENCE = 1200;

/** Où en est la scène, à `mur` millisecondes. Elle ne s'arrête qu'à `tenue`, et seulement si la page n'est pas prête : une page prête n'attend jamais. */
export function horloge(tenue: number) {
  let arret = 0, gele = 0;
  return (mur: number, prete: boolean) => {
    const ms = mur - gele;
    if (!prete && ms >= tenue && !arret) arret = mur;
    if (!arret) return { ms, attente: 0 };
    if (!prete) return { ms: tenue, attente: Math.max(1, mur - arret) };
    gele += mur - arret; arret = 0;
    return { ms: mur - gele, attente: 0 };
  };
}

const json = <T>(f: string) => fetch(BASE + f).then((r) => { if (!r.ok) throw new Error(f); return r.json() as Promise<T>; });
type Moteur = typeof import('./grain/lecteur');
export type Reserve = Promise<{ partition: Partition; logo: Logo; moteur: Moteur }>;
export const charger = (): Reserve => Promise.all([json<Partition>('poses.json'), json<Logo>('logo.json'), import('./grain/lecteur')]).then(([partition, logo, moteur]) => ({ partition, logo, moteur }));

const visible = <T extends HTMLElement>(els: Iterable<T>) => [...els].find((e) => e.getClientRects().length && getComputedStyle(e).visibility !== 'hidden');
/** Le cadre de la photo, le grain et leurs images, tels que la page les pose. `null` : une page sans photo (ville sans couverture), pas d'intro. */
export function mesurer(ac: Element) {
  const une = visible(ac.querySelectorAll<HTMLElement>('[data-une]')), dans = <T extends HTMLElement = HTMLElement>(s: string) => (une ? visible(une.querySelectorAll<T>(s)) : undefined);
  const cadre = dans('.tirage > .cadre, .feuillet, .poste img'), petit = dans('.pose'), geste = petit?.dataset.wcMascot ?? '';
  if (!une || !cadre || !petit || !GESTES.includes(geste)) return null;
  const r = cadre.getBoundingClientRect(), g = petit.getBoundingClientRect(), style = getComputedStyle(cadre);
  let angle = 0;
  for (let x: HTMLElement | null = cadre; x && x !== une; x = x.parentElement) angle += parseFloat(getComputedStyle(x).rotate) || 0;
  const photo = cadre instanceof HTMLImageElement ? cadre : visible(cadre.querySelectorAll('img')); // la photo du café, le timbre de la ville ; rien d'autre : un papier à pois
  const focal = (photo ? getComputedStyle(photo).objectPosition : '').split(' ').map((x) => (x.endsWith('%') ? parseFloat(x) / 100 : 0.5));
  const m: Mesure = {
    largeur: innerWidth, hauteur: innerHeight,
    photo: { cx: (r.left + r.right) / 2, cy: (r.top + r.bottom) / 2, w: cadre.offsetWidth, h: cadre.offsetHeight, angle, bord: parseFloat(style.borderLeftWidth) || (cadre === photo ? parseFloat(style.paddingLeft) : 0), focal: [focal[0] ?? 0.5, focal[1] ?? 0.5], entiere: !!photo && cadre !== photo && getComputedStyle(photo).objectFit !== 'cover' },
    grain: { x: g.left, y: g.top, taille: g.width },
  };
  return { m, photo, petit, geste: geste as Geste };
}

/** Le clic du doigt qui vient de fermer la couche ne touche pas ce qui se trouvait dessous ; le toucher suivant, si. */
function sansClic() {
  const fin = new AbortController(), a = { signal: fin.signal, capture: true };
  addEventListener('click', (e) => { e.preventDefault(); e.stopImmediatePropagation(); fin.abort(); }, a);
  setTimeout(() => { addEventListener('pointerdown', () => fin.abort(), a); }, 0);
  setTimeout(() => fin.abort(), 700);
}

export type Jeu = { quitter: () => void };
/** Pose la couche sur la page et joue. `onFin` : la page est rendue, entière. `null` : rien à jouer ici, la page n'a pas bougé. */
export function jouer(ac: HTMLElement, reserve: Awaited<Reserve>, o: { premiere: boolean; app?: boolean; onContact?: () => void; onFin: () => void }): Jeu | null {
  ac.dataset.intro = ''; // avant de mesurer : les papiers de la page sont déjà posés, aucun n'est en route (accueil.css)
  const vu = mesurer(ac);
  if (!vu) { delete ac.dataset.intro; return null; }
  const hote = document.createElement('div'), densite = Math.min((navigator.hardwareConcurrency || 8) <= 4 ? 2 : 3, devicePixelRatio || 1), { partition: P, logo, moteur } = reserve;
  hote.className = 'wc-intro-host'; hote.setAttribute('aria-hidden', 'true'); hote.dataset.intro = o.premiere ? 'premiere' : 'quotidienne';
  hote.style.cssText = 'position:fixed;inset:0;z-index:100;overflow:clip;contain:strict;touch-action:pan-y';
  const haut = parseFloat(getComputedStyle(ac.querySelector('.ville-bar') ?? ac).paddingTop) || 0;
  const s = creer(hote, P, logo, vu.m, moteur, { premiere: o.premiere, geste: vu.geste, densite, haut });
  hote.firstElementChild!.setAttribute('style', 'position:absolute;inset:0;width:100%;height:100%;pointer-events:none');
  s.dessiner(0);

  // Ce que la page doit avoir avant d'être découverte : sa photo, et la pose fixe où le petit grain finit (absente, on n'attend pas pour elle).
  let manque = 2;
  const pret = () => { manque--; };
  const { photo, petit } = vu;
  const finPhoto = (ok: boolean) => { if (!fini) { s.imprimer(ok ? photo! : null); pret(); } };
  let fini = false;
  if (!photo || (photo.complete && photo.naturalWidth)) finPhoto(!!photo);
  else { photo.loading = 'eager'; photo.decode().then(() => finPhoto(true), () => finPhoto(false)); }

  const fixe = new Image();
  fixe.src = pose(vu.geste, true); fixe.decode().then(pret, pret);
  document.body.appendChild(hote);
  petit.style.visibility = 'hidden';
  petit.dataset.wcVu = ''; // son geste vient d'être joué ici : il ne recommence pas dans la page (page-motion.ts)

  const arrets = new AbortController(), a = { signal: arrets.signal, capture: true, passive: true } as const, heure = horloge(s.tenue);
  let t0 = 0, raf = 0, sortie = 0, frappe = false;
  function rendre() { // la page reprend tout : son grain, ses touchers
    petit.style.visibility = '';
    hote.style.pointerEvents = 'none';
  }
  function finir() {
    if (fini) return;
    fini = true;
    cancelAnimationFrame(raf); clearTimeout(garde); arrets.abort(); rendre(); s.retirer(); hote.remove();
    o.onFin();
  }
  function partir() { if (!sortie && !fini) { sortie = performance.now(); rendre(); } }
  const tick = (now: number) => {
    if (fini) return;
    raf = requestAnimationFrame(tick);
    if (sortie) { const ms = now - sortie; if (ms >= s.sortie) finir(); else s.quitter(Math.max(1, ms)); return; }
    t0 ||= now;
    const { ms, attente } = heure(now - t0, manque <= 0);
    if (attente > PATIENCE) return partir();
    if (ms >= s.contact && !frappe) { frappe = true; o.onContact?.(); }
    if (ms >= s.duree) finir(); else s.dessiner(ms, attente);
  };
  // Un doigt, une touche ou un défilement : la une est là en 150 ms. Le premier toucher ferme, il n'active rien dessous.
  for (const e of ['keydown', 'wheel', 'touchmove'] as const) addEventListener(e, partir, a);
  addEventListener('pointerdown', () => { partir(); sansClic(); }, a);
  if (!o.app) addEventListener('scroll', partir, a); // la webview peut défiler toute seule en se calant au lancement
  addEventListener('resize', finir, a); addEventListener('pagehide', finir, a);
  document.addEventListener('visibilitychange', () => { if (document.hidden) finir(); }, a);
  const garde = setTimeout(finir, s.duree + PATIENCE + 1000); // jamais au-delà, même si l'onglet cale
  raf = requestAnimationFrame(tick);
  return { quitter: partir };
}
