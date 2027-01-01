// L'Accueil dans le navigateur : les envies, « Autour de moi » et « À deux pas », les heures. La ville choisie : scripts/ville.ts.
// La position est demandée au toucher, reste sur l'appareil et ne vaut que cinq minutes (lib/pres).
import { haversineMeters, type LatLon } from '../lib/geo';
import { calerUne } from './caler-une.js';
import { mesure } from '../lib/names';
import { locate, locateMessage } from '../lib/locate';
import { insecable, statusAt, type Times } from '../lib/open-status';
import { PRES_FRESH_MS, presPick, proche, type Pres } from '../lib/pres';
import { tell } from './dhab-signal';
import { playMascot } from './page-motion';
import { go, mount } from './screen';
import { descendre } from './sheet-exit';
import { vue as villeVue } from './ville';

type Ici = LatLon & { at: number };
let ici: Ici | null = null; // lue par « Autour de moi », gardée dans la page seulement
const frais = () => (ici && Date.now() - ici.at < PRES_FRESH_MS ? ici : (ici = null));
const put = (el: Element | null | undefined, text: string) => { if (el && el.textContent !== text) el.textContent = text; };
const reduit = () => matchMedia('(prefers-reduced-motion: reduce)').matches;

// ── Changer de ville ── La page d'avant, barre de la ville comprise, est une feuille qui se déchire par-dessus la neuve, comme pour « À deux pas ».
let choix = -1e6, quittee: { page: HTMLElement; voile: number; cadre: DOMRect } | null = null;
document.addEventListener('click', (e) => { if ((e.target as Element).closest?.('#villes a[data-ville]')) choix = performance.now(); }, true);
document.addEventListener('astro:before-swap', () => {
  const ac = document.querySelector<HTMLElement>('[data-accueil]'), une = ac?.querySelector('[data-une]:not([hidden])'), barre = ac?.querySelector('.ville-bar'), depuis = performance.now() - choix;
  quittee = null; choix = -1e6;
  if (!ac || !une || !barre || depuis > 4000 || reduit() || scrollY > 40) return;
  const page = ac.cloneNode(false) as HTMLElement;
  page.appendChild(barre.cloneNode(true)); page.appendChild(une.cloneNode(true));
  for (const x of [page, ...page.querySelectorAll('*')]) for (const a of ['id', 'data-accueil', 'data-ville', 'data-ville-param', 'data-une', 'data-pousse', 'data-idees', 'data-pres', 'data-intro', 'data-nearby', 'popovertarget']) x.removeAttribute(a);
  // Page déjà prête : « Mes villes » n'a pas fini de sortir. Une copie finit le geste, avec son voile.
  const feuille = document.getElementById('villes'), sort = depuis < 200 && !!feuille?.offsetHeight;
  if (sort) descendre(feuille!, Math.max(1, depuis));
  quittee = { page, voile: sort ? 0 : Math.max(0, 0.42 * (1 - depuis / 300)), cadre: ac.getBoundingClientRect() }; // le voile de « Mes villes » finit de partir avec elle
  document.documentElement.dataset.dechire = ''; // l'écran neuf ne glisse pas : il est déjà à sa place dessous (router.ts, enter)
});
document.addEventListener('astro:after-swap', () => {
  delete document.documentElement.dataset.dechire;
  const q = quittee, ac = document.querySelector<HTMLElement>('[data-accueil]'); quittee = null;
  if (!q || !ac) return;
  const f = document.createElement('div'), papier = document.createElement('div'), voile = document.createElement('i');
  f.className = 'ac-volet ville'; f.inert = true; f.setAttribute('aria-hidden', 'true');
  papier.appendChild(q.page); papier.appendChild(voile); f.appendChild(papier);
  ac.dataset.tourne = ''; ac.insertBefore(f, ac.firstChild);
  const o = f.offsetParent?.getBoundingClientRect() ?? new DOMRect(0, 0), haut = Math.max(0, q.cadre.top);
  f.style.cssText = `top:${haut - o.top}px;left:${-o.left}px;width:${document.documentElement.clientWidth}px;height:${innerHeight - haut}px`;
  q.page.style.cssText += `;position:absolute;top:0;left:${q.cadre.left}px;width:${q.cadre.width}px;height:${q.cadre.height}px;margin:0;--retrait:${q.page.style.getPropertyValue('--retrait') || '0px'}`;
  voile.style.opacity = String(q.voile);
  // Sa photo d'abord, si elle arrive vite : pas de cadre vide sous la déchirure. Un quart de seconde au plus.
  const i = ac.querySelector<HTMLImageElement>('[data-une]:not([hidden]) :is(.tirage, .poste) img'), part = () => { f.dataset.part = ''; window.setTimeout(() => f.remove(), 340); };
  void Promise.race([i ? i.decode().catch(() => {}) : null, new Promise((ok) => setTimeout(ok, 250))]).then(part);
});

mount('[data-accueil]', (root, gone) => {
  const $ = <T extends HTMLElement = HTMLElement>(sel: string) => root.querySelector<T>(sel);
  const idees = $('[data-idees]'), pres = $('[data-une="pres"]'), une = $('[data-une]:not([data-une="pres"])')!;
  const url = new URL(location.href), param = root.dataset.villeParam;

  // « &escale » n'accueille qu'une fois : l'adresse redevient celle de la ville, et le retour montre l'Accueil ordinaire.
  if (param && url.searchParams.get('ville') === param) villeVue(param);
  if (url.searchParams.has('escale')) { url.searchParams.delete('escale'); history.replaceState(history.state, '', url); }

  // ── Les envies ── Titre, pose, photo, motif et gestes changent ensemble ; ville, cadre et barre ne bougent pas.
  let fini = 0;
  function montrer(id: string) {
    if (!idees) return;
    idees.dataset.change = idees.dataset.bouge = '';
    for (const el of idees.querySelectorAll<HTMLElement>('[data-idee]')) { const on = el.dataset.idee === id; el.toggleAttribute('data-part', !on && 'on' in el.dataset); el.toggleAttribute('data-on', on); el.inert = !on; }
    playMascot(idees.querySelector('.id-pose [data-on] [data-wc-mascot]')); // le nouveau grain joue son vrai geste
    clearTimeout(fini); fini = window.setTimeout(() => { delete idees.dataset.change; }, 400); // le geste ne se rejoue pas au retour sur l'écran
  }
  idees?.addEventListener('click', (e) => {
    const t = e.target as Element, b = t.closest<HTMLButtonElement>('[data-envie]');
    if (b || t.closest('[data-touche]')) tell('touche');
    if (!b) return;
    e.preventDefault();
    montrer(b.dataset.envie!); vue();
    // Petit écran, page descendue : le titre et la pose qui viennent de changer reviennent à l'écran.
    if (idees.querySelector('h1')!.getBoundingClientRect().bottom < 48) scrollTo({ top: 0, behavior: reduit() ? 'auto' : 'smooth' });
    idees.querySelector<HTMLElement>('.id-gestes [data-on] :is(button, a:not(.voir))')?.focus({ preventScroll: true }); // le bouton touché vient de s'effacer, au doigt comme au lecteur d'écran
  }, true);
  const vue = () => {
    if (document.hidden || !idees?.getClientRects().length) return;
    try { sessionStorage.setItem('wc:une', JSON.stringify({ ...idees.querySelector<HTMLElement>('.id-infos [data-on]')!.dataset, ville: idees.dataset.idees, jour: new Date().toDateString() })); } catch { /* Explorer montrera la suggestion en entier */ }
    if (idees.dataset.vue !== new Date().toDateString()) tell('vue');
  };

  // ── « À deux pas » ── Un seul motif exact : le bon d'abord, sinon une adresse gardée. Ouverte pour sûr, à moins de 300 m.
  const liste = (): (Pres & { id: string; nom: string; img: string | null; cadrage: string })[] => JSON.parse(pres?.dataset.pres ?? '[]');
  // Sans photo, ou avant une autre adresse : jamais l'image de la précédente.
  const REPLI = '/brand/fallback/tasse.svg';
  const photo = (img: HTMLImageElement, p: { img: string | null; cadrage: string }) => {
    const src = p.img ?? REPLI;
    img.classList.toggle('repli', !p.img);
    if (!img.src.endsWith(src)) { img.removeAttribute('srcset'); img.src = src; img.style.cssText = p.img ? p.cadrage : ''; }
  };
  // Le bon que la une porte déjà ne se rappelle pas une deuxième fois dessous.
  const rappel = $('[data-bon]'), duo = rappel?.parentElement?.classList.contains('duo');
  const doublon = (cache: boolean) => { if (rappel) { rappel.hidden = cache; rappel.parentElement!.classList.toggle('duo', !cache && !!duo); } };
  // L'adresse à deux pas ne se répète pas dans la sélection : une autre du dossier prend sa place, et la rend.
  const place = (id: string | null) => {
    const autre = $('[data-sel][data-autre]'), prise = id && autre ? $(`[data-sel="${CSS.escape(id)}"]:not([data-autre])`) : null;
    if (!autre) return;
    for (const li of root.querySelectorAll<HTMLElement>('[data-sel]')) li.hidden = li === autre ? !prise : li === prise;
  };
  const zone = $('[data-deux-pas-ligne]'), arret = zone?.innerHTML; // le « Premier arrêt » de l'escale, à remettre quand la position ne vaut plus
  function deuxPas(focus = false) {
    const at = frais(), hit = at && pres ? presPick(liste(), at, new Date()) : null;
    if (!pres) return false;
    if (!hit) { if (!pres.hidden) revenir(pres.contains(document.activeElement)); if (zone?.dataset.pres !== undefined) { zone.innerHTML = arret!; place(null); delete zone.dataset.pres; heures(); } return false; }
    const p = hit.p as ReturnType<typeof liste>[number], motif = p.bon ? 'Tu as un bon à y utiliser. ' : 'Tu l’avais gardé dans « À visiter ».';
    const ouvert = statusAt(p.hours!, new Date()).text;
    if (une.dataset.une === 'escale') { // à l'arrivée dans une ville, l'affiche reste : l'adresse prend la ligne du dessous
      const a = zone?.querySelector<HTMLAnchorElement>('[data-ligne]');
      if (!zone || !a) return false;
      zone.dataset.pres = ''; place(p.id);
      put(zone.querySelector('[data-ligne-titre]'), 'À deux pas');
      a.href = p.href; put(a.querySelector('[data-ligne-nom]'), p.nom); put(a.querySelector('[data-ligne-motif]'), p.bon ? 'Un bon à utiliser' : 'À visiter');
      photo(a.querySelector('img')!, p);
      const s = a.querySelector<HTMLElement>('[data-statut]')!; Object.assign(s.dataset, { hours: JSON.stringify(p.hours), lat: String(p.lat), lon: String(p.lon) });
      heures();
      return true;
    }
    pres.querySelectorAll<HTMLAnchorElement>('[data-p-href]').forEach((a) => { a.href = p.href; if (a.querySelector('img')) a.setAttribute('aria-label', p.name); });
    photo(pres.querySelector<HTMLImageElement>('[data-p-img]')!, p);
    put(pres.querySelector('[data-p-nom]'), p.nom); pres.querySelector<HTMLElement>('[data-p-taille]')!.style.cssText = mesure(p.nom); put(pres.querySelector('[data-p-motif]'), motif); put(pres.querySelector('[data-p-statut]'), `${garde(ouvert)}\u00A0· ${proche(hit.m)}`);
    pres.querySelector<HTMLElement>('[data-p-bon]')!.hidden = !p.bon;
    doublon(!!p.bon && rappel?.dataset.bon === p.name);
    place(p.id);
    if (pres.hidden) tourner(une, pres, 'cobalt');
    if (focus) pres.querySelector<HTMLElement>('#pres-titre')!.focus({ preventScroll: true });
    return true;
  }
  const ton = root.dataset.ton;
  /** Une page entière en remplace une autre : l'ancienne, en une feuille, se déchire vers le haut par-dessus la neuve, déjà en place (accueil.css, ac-part). */
  let tour1 = 0;
  function tourner(avant: HTMLElement, apres: HTMLElement, teinte?: string) {
    clearTimeout(tour1); root.querySelector('.ac-volet')?.remove();
    const teinter = () => { if (teinte) root.dataset.ton = teinte; else delete root.dataset.ton; };
    root.dataset.tourne = ''; // chaque pièce est déjà posée dessous : aucune ne rejoue son arrivée
    if (!reduit() && avant.getClientRects().length) {
      const f = document.createElement('div'), copie = avant.cloneNode(true) as HTMLElement;
      f.className = 'ac-volet'; f.inert = true; f.setAttribute('aria-hidden', 'true');
      f.style.setProperty('--retrait', root.style.getPropertyValue('--retrait') || '0px'); // la page neuve se cale sans que l'ancienne bouge
      for (const x of [copie, ...copie.querySelectorAll('*')]) for (const a of ['id', 'data-une', 'data-pousse', 'data-idees', 'data-pres']) x.removeAttribute(a);
      f.appendChild(copie); avant.parentNode!.insertBefore(f, avant);
      const parent = f.offsetParent?.getBoundingClientRect() ?? root.getBoundingClientRect(), r = avant.getBoundingClientRect();
      // Au téléphone, la feuille est tout l'écran : marges et bas de page compris, rien de la page neuve ne dépasse avant la déchirure.
      const tel = innerWidth < 1024, bord = tel ? Math.max(0, r.left) : 0, bas = tel ? Math.max(0, innerHeight - r.bottom) : 0, st = getComputedStyle(avant);
      f.style.cssText += `;top:${r.top - parent.top}px;left:${r.left - bord - parent.left}px;width:${r.width + 2 * bord}px;height:${r.height + bas}px`;
      copie.style.cssText += `;padding:${st.paddingTop} ${parseFloat(st.paddingRight) + bord}px ${parseFloat(st.paddingBottom) + bas}px ${parseFloat(st.paddingLeft) + bord}px`;
      window.setTimeout(() => { if (f.isConnected) teinter(); }, 300); // la barre de la ville change de couleur quand la déchirure l'atteint
      tour1 = window.setTimeout(() => f.remove(), 340);
    } else teinter();
    avant.hidden = true; apres.hidden = false; calerUne(root);
  }
  function revenir(focus = false) {
    doublon(false); place(null); tourner(pres!, une, ton);
    if (focus) { const h = une.querySelector<HTMLElement>('h1')!; h.tabIndex = -1; h.focus({ preventScroll: true }); }
  }
  pres?.querySelector('[data-revenir]')!.addEventListener('click', () => revenir(true));

  root.addEventListener('click', (e) => {
    const a = (e.target as Element).closest<HTMLAnchorElement>('a[data-nearby]');
    if (!a || !('geolocation' in navigator)) return;
    e.preventDefault();
    const label = a.querySelector('[data-nearby-label]')!, indice = a.closest('[data-nearby-zone]')!.querySelector('[data-nearby-hint]');
    if (a.getAttribute('aria-busy') === 'true') return;
    a.setAttribute('aria-busy', 'true'); put(label, 'Localisation…'); put(indice, '');
    for (const p of liste().slice(0, 4)) new Image().src = p.img ?? REPLI; // prête avant la position : pas d'autre image en attendant
    const fini = () => { a.removeAttribute('aria-busy'); put(label, 'Autour de moi'); };
    locate().then(async (pos) => {
      const vise = presPick(liste(), pos, new Date())?.p as ReturnType<typeof liste>[number] | undefined;
      if (vise) { const i = new Image(); i.src = vise.img ?? REPLI; await Promise.race([i.decode().catch(() => {}), new Promise((ok) => setTimeout(ok, 600))]); } // sa photo est prête : pas de cadre vide sous la déchirure
      ici = { ...pos, at: Date.now() };
      // Stockage refusé (Safari « Bloquer tous les cookies ») : on part quand même, Explorer s'ouvre sans tri par distance.
      try { sessionStorage.setItem('wc:near', JSON.stringify(pos)); } catch { /* sans tri */ }
      fini();
      if (!root.isConnected) return;
      const la = deuxPas(true); heures(); // les distances s'écrivent sous la feuille : la page qu'on quitte ne bouge pas
      if (la) { if (une.dataset.une !== 'escale') scrollTo({ top: 0, behavior: reduit() ? 'auto' : 'smooth' }); return; }
      go(a.href); // rien à soi tout près : la liste de la ville, au plus proche d'abord
    }, (err) => { fini(); put(indice, locateMessage(err?.code)); indice?.scrollIntoView({ block: 'center', behavior: reduit() ? 'auto' : 'smooth' }); });
  }, true);

  // ── Les heures ── À l'arrivée, chaque minute et au retour : aucune promesse d'ouverture périmée. Les distances s'effacent avec la position.
  // Sans réseau, l'horaire est celui de la dernière visite : on le dit.
  const garde = (texte: string) => (navigator.onLine ? insecable(texte) : `Horaire enregistré : ${texte.toLowerCase().replace(' · ', ', ').replace(/^ouvert (?=jusqu)/, '')}`);
  function heures() {
    if (!root.isConnected) return;
    const now = new Date(), at = frais();
    for (const s of root.querySelectorAll<HTMLElement>('[data-statut]:not(.ac-volet *)')) {
      if (s.dataset.hours) { const st = statusAt(JSON.parse(s.dataset.hours) as Times, now); s.dataset.openStatus = st.state; put(s.querySelector('[data-open-text]'), garde(st.text)); }
      const d = s.querySelector<HTMLElement>('[data-distance]')!;
      d.hidden = !at;
      if (at) put(d, proche(haversineMeters(at, { lat: Number(s.dataset.lat), lon: Number(s.dataset.lon) })));
    }
  }
  let timer = 0;
  // « Dans ton carnet » dure deux heures, page restée ouverte comprise : la suivante se relit au serveur.
  // Un lien au foyer ou un téléphone en avance : la relecture n'a rien changé, elle se retente à la minute suivante, vingt fois au plus, sans compter le temps hors ligne.
  let essais = 0;
  const passee = () => { const fin = une.dataset.jusqua; return !document.hidden && !document.querySelector('.wc-intro-host') && navigator.onLine && !!fin && Date.now() >= Date.parse(fin) && essais++ < 20; };
  const tour = () => { if (root.isConnected) { if (passee()) document.dispatchEvent(new Event('wc:relire')); heures(); if (pres && (!pres.hidden || zone?.dataset.pres !== undefined)) deuxPas(); vue(); } };
  const tick = () => { tour(); timer = window.setTimeout(tick, 60_050 - (Date.now() % 60_000)); };
  // L'horloge figée des tests ne vaut que pour le serveur : le premier passage ne réécrit que ce qui a changé depuis.
  tick();
  document.addEventListener('visibilitychange', () => { if (!document.hidden) tour(); }, { signal: gone });
  document.addEventListener('astro:after-swap', tour, { signal: gone });
  gone.addEventListener('abort', () => clearTimeout(timer));
  // La place des commandes : mesurée avant la première image, puis quand les polices arrivent, quand l'écran tourne ou qu'on y revient.
  // La hauteur seule ne compte pas : au défilement, Safari replie sa barre d'adresse.
  let large = innerWidth;
  const caler = (tenir = false) => { if (root.isConnected) calerUne(root, tenir); };
  caler();
  document.fonts?.ready.then(() => caler());
  addEventListener('resize', () => { if (innerWidth !== large) { large = innerWidth; caler(); } }, { signal: gone });
  document.addEventListener('astro:after-swap', () => caler(), { signal: gone });
  document.addEventListener('wc:hors', () => { tour(); caler(!navigator.onLine); }, { signal: gone }); // le bandeau « Hors ligne » pousse la page
  if (une.dataset.une === 'escale') deuxPas();

  $('[data-remonter]')?.addEventListener('click', (e) => { e.preventDefault(); scrollTo({ top: 0, behavior: reduit() ? 'auto' : 'smooth' }); }, true);
});

// ── La loupe ── Le champ s'ouvre sur place, clavier compris ; ailleurs qu'à l'Accueil, elle mène à Explorer.
document.addEventListener('click', (e) => {
  const a = (e.target as Element).closest<HTMLAnchorElement>('a[data-chercher]'), feuille = document.querySelector<HTMLElement>('main [data-recherche]');
  if (!a || !feuille || e.metaKey || e.ctrlKey || e.shiftKey) return;
  e.preventDefault();
  feuille.showPopover();
  feuille.querySelector<HTMLInputElement>('input[type=search]')!.focus();
}, true);
mount('[data-recherche]', (feuille) => { feuille.addEventListener('submit', () => feuille.hidePopover(), true); });
