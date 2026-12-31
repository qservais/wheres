// L'introduction « Le grain colle la une » : mesure le vrai Accueil, attend ce qui manque, joue la scène (intro-scene.ts) et rend la page.
// Ne décide pas quand jouer (Intro.astro), ne touche ni stockage ni serveur.
import { creer, type Geste, type Logo, type Mesure, type Partition } from './intro-scene';

export const BASE = '/motion/intro/';
/** Le geste de chaque une, et les grains à charger pour lui (les noms de la partition : tests/unit/intro.test.ts les compare). */
export const GESTES: Record<string, { geste: Geste; grains: string[] }> = {
  magazine: { geste: 'photo', grains: ['photo'] },
  dhab: { geste: 'sante', grains: ['latte'] },
  pres: { geste: 'trouve', grains: ['nearby'] },
  escale: { geste: 'drapeau', grains: ['orient'] }, // la carte dépliée, avant et après la photo
  carnet: { geste: 'passeport', grains: ['passeport'] },
};
/** Sans eux, rien ne se dessine ; les autres peuvent arriver pendant que ça joue. */
export const ENTREE = ['fete3', 'lookout'];
export const FLANERIE = ['orient', 'discover', 'vide'];
/** Page pas prête : le grain regarde autour de lui, au plus ce temps. */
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

const image = (src: string, vite = false) => new Promise<HTMLImageElement>((ok, non) => { const i = new Image(); if (vite) i.fetchPriority = 'high'; i.onload = () => ok(i); i.onerror = non; i.src = src; });
const json = <T>(f: string) => fetch(BASE + f).then((r) => { if (!r.ok) throw new Error(f); return r.json() as Promise<T>; });
export type Reserve = Promise<{ partition: Partition; logo: Logo; entree: HTMLImageElement[] }>;
export const charger = (): Reserve => Promise.all([json<Partition>('poses.json'), json<Logo>('logo.json'), Promise.all(ENTREE.map((n) => image(`${BASE}grain/${n}.webp`, true)))]).then(([partition, logo, entree]) => ({ partition, logo, entree }));

const visible = <T extends HTMLElement>(els: Iterable<T>) => [...els].find((e) => e.getClientRects().length && getComputedStyle(e).visibility !== 'hidden');
const url = (css: string) => /url\(["']?(.+?)["']?\)/.exec(css)?.[1];
/** Le cadre de la photo, le grain et leurs images, tels que la page les pose. `null` : une page sans photo (ville sans couverture), pas d'intro. */
export function mesurer(ac: Element) {
  const une = visible(ac.querySelectorAll<HTMLElement>('[data-une]')), dans = <T extends HTMLElement = HTMLElement>(s: string) => (une ? visible(une.querySelectorAll<T>(s)) : undefined);
  const cadre = dans('.tirage > .cadre, .feuillet, .poste img'), petit = dans('.pose');
  if (!une || !cadre || !petit) return null;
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
  return { m, photo, petit, une: une.dataset.une! };
}

/** Le grain de la page, dessin et papier découpé, à sa taille exacte. */
async function leSien(el: HTMLElement, cote: number) {
  const s = getComputedStyle(el), fond = url(s.backgroundImage.split(', url').map((x, i) => (i ? `url${x}` : x)).pop() ?? ''), dessin = el instanceof HTMLImageElement ? el.src : url(s.backgroundImage);
  const [a, b] = await Promise.all([fond ? image(fond) : null, dessin ? image(dessin) : null]);
  const t = document.createElement('canvas'), n = Math.ceil(cote * (devicePixelRatio || 1));
  t.width = t.height = n;
  const c = t.getContext('2d')!;
  for (const i of [a, b]) if (i) c.drawImage(i, 0, 0, n, n);
  return t;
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
  const vu = mesurer(ac), joue = vu && GESTES[vu.une];
  if (!vu || !joue) { delete ac.dataset.intro; return null; }
  const hote = document.createElement('div'), densite = Math.min((navigator.hardwareConcurrency || 8) <= 4 ? 2 : 3, devicePixelRatio || 1), { partition: P, logo, entree } = reserve;
  hote.className = 'wc-intro-host'; hote.setAttribute('aria-hidden', 'true'); hote.dataset.intro = o.premiere ? 'premiere' : 'quotidienne';
  hote.style.cssText = 'position:fixed;inset:0;z-index:100;overflow:clip;contain:strict;touch-action:pan-y';
  const haut = parseFloat(getComputedStyle(ac.querySelector('.ville-bar') ?? ac).paddingTop) || 0;
  const s = creer(hote, P, logo, vu.m, { premiere: o.premiere, geste: joue.geste, densite, haut });
  hote.firstElementChild!.setAttribute('style', 'position:absolute;inset:0;width:100%;height:100%;pointer-events:none');
  const cote = P.dessins.case;
  ENTREE.forEach((n, i) => s.donner(n, entree[i], cote));
  s.dessiner(0);

  // Ce que la page doit avoir avant d'être découverte : sa photo, son grain, et le geste du grand grain.
  let manque = 2;
  const pret = () => { manque--; };
  const { photo, petit } = vu;
  const finPhoto = (ok: boolean) => { if (!fini) { s.imprimer(ok ? photo! : null); pret(); } };
  let fini = false;
  if (!photo || (photo.complete && photo.naturalWidth)) finPhoto(!!photo);
  else { photo.loading = 'eager'; photo.decode().then(() => finPhoto(true), () => finPhoto(false)); }
  Promise.all([...joue.grains.map((n) => image(`${BASE}grain/${n}.webp`).then((i) => s.donner(n, i, cote))), leSien(petit, vu.m.grain.taille).then((t) => s.donner('petit', t, cote))]).then(pret, () => partir());
  for (const n of FLANERIE) image(`${BASE}grain/${n}.webp`).then((i) => s.donner(n, i, cote), () => {}); // absent, « lookout » tient la pose

  document.body.appendChild(hote);
  petit.style.visibility = 'hidden';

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
