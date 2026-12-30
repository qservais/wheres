// L'Accueil dans le navigateur : les envies, « Autour de moi » et « À deux pas », les heures, la ville choisie.
// La position est demandée au toucher, reste sur l'appareil et ne vaut que cinq minutes (lib/pres).
import { navigate } from 'astro:transitions/client';
import { haversineMeters, type LatLon } from '../lib/geo';
import { locate, locateMessage } from '../lib/locate';
import { statusAt, type Times } from '../lib/open-status';
import { meters, PRES_FRESH_MS, presPick, type Pres } from '../lib/pres';
import { VILLE_COOKIE } from '../lib/ville';
import { tell } from './dhab-signal';
import { go, mount } from './screen';

type Ici = LatLon & { at: number };
let ici: Ici | null = null; // lue par « Autour de moi », gardée dans la page seulement
const frais = () => (ici && Date.now() - ici.at < PRES_FRESH_MS ? ici : (ici = null));
const put = (el: Element | null | undefined, text: string) => { if (el && el.textContent !== text) el.textContent = text; };
const reduit = () => matchMedia('(prefers-reduced-motion: reduce)').matches;

// ── Ville ── Le choix explicite est gardé par l'appareil ; l'affiche de bienvenue ne revient pas à chaque passage.
const VUES = 'wc:villes';
const vues = (): string[] => { try { return JSON.parse(localStorage.getItem(VUES) ?? '[]'); } catch { return []; } };
function choisir(slug: string) {
  document.cookie = `${VILLE_COOKIE}=${slug}; path=/; max-age=31536000; samesite=lax${location.protocol === 'https:' ? '; secure' : ''}`;
  try { localStorage.setItem(VUES, JSON.stringify([...new Set([...vues(), slug])])); } catch { /* stockage refusé : l'affiche reviendra */ }
}

mount('[data-accueil]', (root, gone) => {
  const $ = <T extends HTMLElement = HTMLElement>(sel: string) => root.querySelector<T>(sel);
  const idees = $('[data-idees]'), pres = $('[data-une="pres"]'), une = $('[data-une]:not([data-une="pres"])')!;
  const url = new URL(location.href), param = root.dataset.villeParam;

  // L'écran sans ville dans son adresse revient de la mémoire du routeur : si on a changé de ville entre-temps, c'est la nouvelle qu'on ouvre.
  const suivre = () => {
    if (!root.isConnected || !param || new URL(location.href).searchParams.has('ville')) return;
    const choisie = new RegExp(`(?:^|; )${VILLE_COOKIE}=([a-z0-9-]+)`).exec(document.cookie)?.[1];
    if (choisie && choisie !== root.dataset.ville && document.querySelector(`#villes a[data-ville="${choisie}"]`)) navigate(`${location.pathname}?ville=${choisie}`, { history: 'replace' });
  };
  document.addEventListener('astro:page-load', suivre, { signal: gone });

  // « &escale » n'accueille qu'une fois : l'adresse redevient celle de la ville, et le retour montre l'Accueil ordinaire.
  if (param && url.searchParams.get('ville') === param) choisir(param);
  if (url.searchParams.has('escale')) { url.searchParams.delete('escale'); history.replaceState(history.state, '', url); }

  // ── Les envies ── Titre, pose, photo, motif et gestes changent ensemble ; ville, cadre et barre ne bougent pas.
  function montrer(id: string) {
    if (!idees) return;
    for (const el of idees.querySelectorAll<HTMLElement>('[data-idee]')) { const on = el.dataset.idee === id; el.toggleAttribute('data-on', on); el.inert = !on; }
  }
  idees?.addEventListener('click', (e) => {
    const t = e.target as Element, b = t.closest<HTMLButtonElement>('[data-envie]');
    if (b || t.closest('[data-touche]')) tell('touche');
    if (!b) return;
    e.preventDefault();
    montrer(b.dataset.envie!);
    idees.querySelector<HTMLElement>('.id-gestes [data-on] :is(button, a:not(.voir))')?.focus({ preventScroll: true }); // le bouton touché vient de s'effacer, au doigt comme au lecteur d'écran
  }, true);
  const vue = () => { if (!document.hidden && idees?.getClientRects().length && idees.dataset.vue !== new Date().toDateString()) tell('vue'); };

  // ── « À deux pas » ── Un seul motif exact : le bon d'abord, sinon une adresse gardée. Ouverte pour sûr, à moins de 300 m.
  const liste = (): (Pres & { id: string; nom: string; img: string | null; cadrage: string })[] => JSON.parse(pres?.dataset.pres ?? '[]');
  // Sans photo, ou avant une autre adresse : jamais l'image de la précédente.
  const REPLI = '/brand/fallback/cafe-praline.svg';
  const photo = (img: HTMLImageElement, p: { img: string | null; cadrage: string }) => {
    const src = p.img ?? REPLI;
    img.classList.toggle('repli', !p.img);
    if (!img.src.endsWith(src)) { img.removeAttribute('srcset'); img.src = src; img.style.cssText = p.img ? p.cadrage : ''; }
  };
  const zone = $('[data-deux-pas-ligne]'), arret = zone?.innerHTML; // le « Premier arrêt » de l'escale, à remettre quand la position ne vaut plus
  function deuxPas(focus = false) {
    const at = frais(), hit = at && pres ? presPick(liste(), at, new Date()) : null;
    if (!pres) return false;
    if (!hit) { if (!pres.hidden) revenir(); if (zone?.dataset.pres !== undefined) { zone.innerHTML = arret!; delete zone.dataset.pres; heures(); } return false; }
    const p = hit.p as ReturnType<typeof liste>[number], motif = p.bon ? 'Tu as un bon à y utiliser. ' : 'Tu l’avais gardé dans « À visiter ».';
    const ouvert = statusAt(p.hours!, new Date()).text;
    if (une.dataset.une === 'escale') { // à l'arrivée dans une ville, l'affiche reste : l'adresse prend la ligne du dessous
      const a = zone?.querySelector<HTMLAnchorElement>('[data-ligne]');
      if (!zone || !a) return false;
      zone.dataset.pres = '';
      put(zone.querySelector('[data-ligne-titre]'), 'À deux pas');
      a.href = p.href; put(a.querySelector('[data-ligne-nom]'), p.nom); put(a.querySelector('[data-ligne-motif]'), p.bon ? 'Un bon à utiliser' : 'À visiter');
      photo(a.querySelector('img')!, p);
      const s = a.querySelector<HTMLElement>('[data-statut]')!; Object.assign(s.dataset, { hours: JSON.stringify(p.hours), lat: String(p.lat), lon: String(p.lon) });
      heures();
      return true;
    }
    pres.querySelectorAll<HTMLAnchorElement>('[data-p-href]').forEach((a) => { a.href = p.href; if (a.querySelector('img')) a.setAttribute('aria-label', p.name); });
    photo(pres.querySelector<HTMLImageElement>('[data-p-img]')!, p);
    put(pres.querySelector('[data-p-nom]'), p.nom); put(pres.querySelector('[data-p-motif]'), motif); put(pres.querySelector('[data-p-statut]'), `${ouvert} · ${meters(hit.m)}`);
    pres.querySelector<HTMLElement>('[data-p-bon]')!.hidden = !p.bon;
    if (pres.hidden) { une.hidden = true; pres.hidden = false; root.dataset.ton = 'cobalt'; }
    if (focus) pres.querySelector<HTMLElement>('#pres-titre')!.focus({ preventScroll: true });
    return true;
  }
  const ton = root.dataset.ton;
  function revenir(focus = false) {
    pres!.hidden = true; une.hidden = false;
    if (ton) root.dataset.ton = ton; else delete root.dataset.ton;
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
    const fini = () => { a.removeAttribute('aria-busy'); put(label, 'Autour de moi'); };
    locate().then((pos) => {
      ici = { ...pos, at: Date.now() };
      // Stockage refusé (Safari « Bloquer tous les cookies ») : on part quand même, Explorer s'ouvre sans tri par distance.
      try { sessionStorage.setItem('wc:near', JSON.stringify(pos)); } catch { /* sans tri */ }
      fini(); heures();
      if (!root.isConnected) return;
      if (deuxPas(true)) { if (une.dataset.une !== 'escale') scrollTo({ top: 0, behavior: reduit() ? 'auto' : 'smooth' }); return; }
      go(a.href); // rien à soi tout près : la liste de la ville, au plus proche d'abord
    }, (err) => { fini(); put(indice, locateMessage(err?.code)); });
  }, true);

  // ── Les heures ── À l'arrivée, chaque minute et au retour : aucune promesse d'ouverture périmée. Les distances s'effacent avec la position.
  function heures() {
    if (!root.isConnected) return;
    const now = new Date(), at = frais();
    for (const s of root.querySelectorAll<HTMLElement>('[data-statut]')) {
      if (s.dataset.hours) { const st = statusAt(JSON.parse(s.dataset.hours) as Times, now); s.dataset.openStatus = st.state; put(s.querySelector('[data-open-text]'), st.text); }
      const d = s.querySelector<HTMLElement>('[data-distance]')!;
      d.hidden = !at;
      if (at) put(d, meters(haversineMeters(at, { lat: Number(s.dataset.lat), lon: Number(s.dataset.lon) })));
    }
  }
  let timer = 0;
  const tour = () => { if (root.isConnected) { heures(); if (pres && (!pres.hidden || zone?.dataset.pres !== undefined)) deuxPas(); vue(); } };
  const tick = () => { tour(); timer = window.setTimeout(tick, 60_050 - (Date.now() % 60_000)); };
  // L'horloge figée des tests ne vaut que pour le serveur : le premier passage ne réécrit que ce qui a changé depuis.
  tick();
  document.addEventListener('visibilitychange', () => { if (!document.hidden) tour(); }, { signal: gone });
  document.addEventListener('astro:after-swap', tour, { signal: gone });
  gone.addEventListener('abort', () => clearTimeout(timer));
  if (une.dataset.une === 'escale') deuxPas();

  $('[data-remonter]')?.addEventListener('click', (e) => { e.preventDefault(); scrollTo({ top: 0, behavior: reduit() ? 'auto' : 'smooth' }); }, true);
});

// ── « Mes villes » ── Une ville déjà ouverte ici ne rejoue pas son affiche.
mount('[data-villes]', (sheet) => {
  sheet.addEventListener('click', (e) => {
    const a = (e.target as Element).closest<HTMLAnchorElement>('a[data-ville]');
    if (!a) return;
    if (vues().includes(a.dataset.ville!)) { const u = new URL(a.href); u.searchParams.delete('escale'); a.href = u.href; }
    choisir(a.dataset.ville!);
    sheet.hidePopover();
  }, true);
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
