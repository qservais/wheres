// L'introduction « Le grain colle la une » : mesure le vrai Accueil, attend ce qui manque, joue la scène (intro-scene.ts) et rend la page.
// Ne décide pas quand jouer (Intro.astro), ne touche ni stockage ni serveur.
import { pose } from './page-motion';
import { creer, places, type Geste, type Logo, type Mesure, type Partition, type Ticket } from './intro-scene';

export const BASE = '/motion/intro/';
/** Le geste du petit grain, quand il ressort de derrière la photo, est celui de la page (`data-wc-mascot`) : il finit à sa place. */
export const GESTES: readonly string[] = ['photo', 'latte', 'lookout', 'orient', 'walk', 'celebrate'] satisfies Geste[];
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
  return { m, photo, petit, geste: geste as Geste, ticket: cadre.matches('.feuillet') ? cadre : null };
}

/** Le vrai ticket de la visite, relevé là où la page l'a composé, ses rotations mises à plat le temps d'une mesure (rien n'est peint entre-temps). Il vaut pour toute ville : rien ici ne connaît son contenu. */
export function releverTicket(feuillet: HTMLElement): Ticket {
  const penches = [feuillet, ...feuillet.querySelectorAll<HTMLElement>('*')].filter((e) => parseFloat(getComputedStyle(e).rotate)), angles = new Map(penches.map((e) => [e, parseFloat(getComputedStyle(e).rotate)])), avant = penches.map((e) => e.style.rotate);
  for (const e of penches) e.style.rotate = 'none';
  const o = feuillet.getBoundingClientRect(), blocs = new Map<HTMLElement, Ticket['blocs'][number]>();
  const bloc = (n: Node) => { // le bloc penché qui porte ce nœud, ou lui-même ; le ticket, lui, penche déjà avec la feuille
    let e = n instanceof HTMLElement ? n : n.parentElement!; while (e !== feuillet && !angles.has(e)) e = e.parentElement!;
    const r = e.getBoundingClientRect();
    if (!blocs.has(e)) blocs.set(e, { centre: [(r.left + r.right) / 2 - o.left, (r.top + r.bottom) / 2 - o.top], angle: e === feuillet ? 0 : angles.get(e)!, signes: [], cadres: [], images: [] });
    return blocs.get(e)!;
  };
  const textes = document.createTreeWalker(feuillet, NodeFilter.SHOW_TEXT), ou = document.createRange();
  for (let n = textes.nextNode(); n; n = textes.nextNode()) {
    const s = getComputedStyle(n.parentElement!), police = `${s.fontStyle} ${s.fontWeight} ${s.fontSize} ${s.fontFamily}`, b = bloc(n);
    let k = 0;
    for (const c of n.nodeValue!) {
      ou.setStart(n, k); ou.setEnd(n, (k += c.length));
      const r = ou.getBoundingClientRect();
      if (c.trim() && r.width) b.signes.push({ c: s.textTransform === 'uppercase' ? c.toLocaleUpperCase('fr') : c, x: r.left - o.left, y: r.top - o.top, h: r.height, police });
    }
  }
  for (const e of feuillet.querySelectorAll<HTMLElement>('.f-cachet')) for (const quoi of ['::before', '::after']) {
    const s = getComputedStyle(e, quoi), r = e.getBoundingClientRect(), dans = parseFloat(s.top) || 0, trait = parseFloat(s.borderTopWidth) || 0;
    if (trait) bloc(e).cadres.push({ x: r.left - o.left + dans, y: r.top - o.top + dans, w: r.width - 2 * dans, h: r.height - 2 * dans, trait, rayon: parseFloat(s.borderTopLeftRadius) || 0 });
  }
  for (const e of feuillet.querySelectorAll<HTMLElement>('.f-cachet *')) { // les filets : un cadre sans hauteur
    const r = e.getBoundingClientRect(), trait = parseFloat(getComputedStyle(e).borderBottomWidth) || 0;
    if (trait) bloc(e).cadres.push({ x: r.left - o.left, y: r.bottom - o.top - trait, w: r.width, h: trait, trait, rayon: 0 });
  }
  for (const img of feuillet.querySelectorAll('img')) { const r = img.getBoundingClientRect(); if (r.width && img.naturalWidth) bloc(img).images.push({ img, x: r.left - o.left, y: r.top - o.top, w: r.width, h: r.height }); }
  penches.forEach((e, i) => { e.style.rotate = avant[i]; });
  return { blocs: [...blocs.values()] };
}

/** Le clic du doigt qui vient de fermer la couche ne touche pas ce qui se trouvait dessous ; le toucher suivant, si. */
function sansClic() {
  const fin = new AbortController(), a = { signal: fin.signal, capture: true };
  addEventListener('click', (e) => { e.preventDefault(); e.stopImmediatePropagation(); fin.abort(); }, a);
  setTimeout(() => { addEventListener('pointerdown', () => fin.abort(), a); }, 0);
  setTimeout(() => fin.abort(), 700);
}

/** Très grand texte, écran tourné : la photo descend trop bas pour que le grain la colle, debout et entier. Pas d'introduction, plutôt qu'un grain minuscule. */
export const assezDePlace = (P: Partition, m: Mesure, haut = 0) => places(P, m, haut).S >= 120;

export type Jeu = { quitter: () => void };
/** Pose la couche sur la page et joue. `onFin` : la page est rendue, entière. `null` : rien à jouer ici, la page n'a pas bougé. */
export function jouer(ac: HTMLElement, reserve: Awaited<Reserve>, o: { premiere: boolean; app?: boolean; onContact?: () => void; /** `vue` : faux si la feuille du jour n'était pas prête et que la page a repris la main. */ onFin: (vue: boolean) => void }): Jeu | null {
  ac.dataset.intro = ''; // avant de mesurer : les papiers de la page sont déjà posés, aucun n'est en route (accueil.css)
  const vu = mesurer(ac);
  if (!vu) { delete ac.dataset.intro; return null; }
  const haut = parseFloat(getComputedStyle(ac.querySelector('.ville-bar') ?? ac).paddingTop) || 0;
  if (!assezDePlace(reserve.partition, vu.m, haut)) { delete ac.dataset.intro; return null; }
  const hote = document.createElement('div'), densite = Math.min((navigator.hardwareConcurrency || 8) <= 4 ? 2 : 3, devicePixelRatio || 1), { partition: P, logo, moteur } = reserve;
  hote.className = 'wc-intro-host'; hote.setAttribute('aria-hidden', 'true'); hote.dataset.intro = o.premiere ? 'premiere' : 'quotidienne';
  hote.style.cssText = 'position:fixed;inset:0;z-index:100;overflow:clip;contain:strict;touch-action:pan-y';
  const s = creer(hote, P, logo, vu.m, moteur, { premiere: o.premiere, geste: vu.geste, densite, haut });
  hote.firstElementChild!.setAttribute('style', 'position:absolute;inset:0;width:100%;height:100%;pointer-events:none');
  s.dessiner(0);

  // La feuille du jour s'imprime dès que la page l'a. Si elle manque au moment d'entrer, on n'attend pas : la page, tout de suite.
  let prete = false, fini = false;
  const { photo, petit, ticket } = vu;
  const imprimer = (ok: boolean) => { if (fini || prete) return; if (ticket && ok) s.imprimerTicket(releverTicket(ticket)); else if (ticket) return; else s.imprimer(ok ? photo! : null); prete = true; };
  if (ticket && !photo) imprimer(true);
  else if (!photo || (photo.complete && photo.naturalWidth)) imprimer(!!photo);
  else { photo.loading = 'eager'; photo.decode().then(() => imprimer(true), () => imprimer(false)); }
  new Image().src = pose(vu.geste, true); // la pose fixe où le petit grain finit : demandée, jamais attendue
  document.body.appendChild(hote);
  petit.style.visibility = 'hidden';
  petit.dataset.wcVu = ''; // son geste vient d'être joué ici : il ne recommence pas dans la page (page-motion.ts)

  const arrets = new AbortController(), a = { signal: arrets.signal, capture: true, passive: true } as const;
  const racine = document.documentElement;
  let t0 = 0, raf = 0, sortie = 0, frappe = false, vue = true;
  function rendre() { // la page reprend tout : son grain, ses touchers
    petit.style.visibility = '';
    hote.style.pointerEvents = 'none';
  }
  function finir() {
    if (fini) return;
    fini = true;
    cancelAnimationFrame(raf); clearTimeout(garde); arrets.abort(); rendre(); s.retirer(); hote.remove();
    o.onFin(vue); delete racine.dataset.introRendue;
  }
  function partir() { if (!sortie && !fini) { sortie = performance.now(); rendre(); } }
  const tick = (now: number) => {
    if (fini) return;
    raf = requestAnimationFrame(tick);
    if (sortie) { const ms = now - sortie; if (ms >= s.sortie) finir(); else s.quitter(Math.max(1, ms)); return; }
    t0 ||= now;
    const ms = now - t0;
    if (ms >= s.tenue && !prete) { vue = false; return partir(); }
    if (ms >= s.contact && !frappe) { frappe = true; o.onContact?.(); }
    if (ms >= s.rendue) racine.dataset.introRendue = ''; // la photo est toute découverte : l'étiquette se colle, avant la fin
    if (ms >= s.duree) finir(); else s.dessiner(ms);
  };
  // Un doigt, une touche ou un défilement : la une est là en 150 ms. Le premier toucher ferme, il n'active rien dessous.
  for (const e of ['keydown', 'wheel', 'touchmove'] as const) addEventListener(e, partir, a);
  addEventListener('pointerdown', () => { partir(); sansClic(); }, a);
  if (!o.app) addEventListener('scroll', partir, a); // la webview peut défiler toute seule en se calant au lancement
  addEventListener('resize', finir, a); addEventListener('pagehide', finir, a);
  document.addEventListener('visibilitychange', () => { if (document.hidden) finir(); }, a);
  const garde = setTimeout(finir, s.duree + 1000); // jamais au-delà, même si l'onglet cale
  raf = requestAnimationFrame(tick);
  return { quitter: partir };
}
