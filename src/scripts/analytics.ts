// Mesure d'audience (Google Analytics 4 par Tag Manager). Rien ne se charge, aucun cookie n'est posé et rien ne part chez Google avant un « Accepter ».
// Le même code sert le site et l'app, qui affiche le site : `platform` les distingue. Le conteneur : docs/mesure-audience.md.
import { mount } from './screen';

const GTM = 'GTM-MHTBQ5JL';
const KEY = 'wc:mesure'; // { ok, at } : le choix, reposé après six mois
const MEMBER = 'wc:mesure:membre';
const LIFE = 182 * 864e5;
const PARAMS = ['page_location', 'page_title', 'page_referrer', 'page_type', 'city', 'cafe', 'method', 'item'] as const;
type Params = Partial<Record<(typeof PARAMS)[number], string>>;

/** Adresse sans rien de personnel : ni recherche, ni jeton, ni retour de connexion, ni pseudo. Seules restent les étiquettes de campagne. */
export function cleanUrl(href: string): string {
  const u = new URL(href), kept = new URLSearchParams([...u.searchParams].filter(([k]) => /^utm_[a-z]+$/.test(k)));
  return u.origin + u.pathname.replace(/^(\/[a-z]{2}\/membres\/).+$/, '$1profil/') + (kept.size ? `?${kept}` : '');
}
/** De quelle page il s'agit, d'après son seul chemin. */
export function pageOf(path: string): Pick<Params, 'page_type' | 'city' | 'cafe'> {
  const [, a, b, c, d] = path.split('/').filter(Boolean); // [langue, …]
  if (!a) return { page_type: 'accueil' };
  if (a !== 'belgique') return { page_type: a };
  if (c === 'quartier' || c === 'cafes') return { page_type: c === 'quartier' ? 'quartier' : 'theme', city: b };
  return c && !d ? { page_type: 'cafe', city: b, cafe: c } : { page_type: 'ville', city: b };
}

const w = globalThis as unknown as { dataLayer?: unknown[] };
const choice = (): boolean | null => {
  try {
    const c = JSON.parse(localStorage.getItem(KEY) ?? 'null') as { ok: boolean; at: number } | null;
    return c && Date.now() - c.at < LIFE ? c.ok : null;
  } catch { return null; } // stockage refusé : pas de choix, donc pas de mesure
};
let on = false, from = '';
function gtag(..._: unknown[]) { w.dataLayer!.push(arguments); } // Tag Manager attend l'objet `arguments`, pas un tableau

/** Un événement. Sans accord, ne fait rien. Tag Manager garde les valeurs d'un envoi à l'autre : on les remet toutes à zéro. */
export function track(event: string, params: Params = {}) {
  if (!on) return;
  w.dataLayer!.push({ event, ...Object.fromEntries(PARAMS.map((k) => [k, undefined])), ...pageOf(location.pathname), page_location: cleanUrl(location.href), page_title: title(), ...params });
}
const title = () => (/\/membres\//.test(location.pathname) ? 'Page de membre' : document.title);

function view() {
  if (!on) return;
  const page_location = cleanUrl(location.href);
  if (page_location === from) return; // même écran : un filtre, une feuille ouverte
  const page_referrer = from || (document.referrer ? cleanUrl(document.referrer) : '');
  from = page_location;
  gtag('set', { page_location, page_title: title(), page_referrer }); // les événements automatiques de Google n'utilisent que ces valeurs
  track('page_view', { page_referrer });
}

function start() {
  if (w.dataLayer) return;
  const member = document.querySelector<HTMLMetaElement>('meta[name="wc-me"]')?.content ? 'oui' : 'non';
  w.dataLayer = [];
  gtag('consent', 'default', { ad_storage: 'denied', ad_user_data: 'denied', ad_personalization: 'denied', analytics_storage: 'granted' });
  w.dataLayer.push({ platform: document.documentElement.dataset.app ?? 'web', member, page_location: cleanUrl(location.href) });
  w.dataLayer.push({ 'gtm.start': Date.now(), event: 'gtm.js' });
  // Rien avant que Tag Manager soit prêt : un événement en file passerait devant la balise Google, qui démarrerait sans ses réglages
  // (page vue en double, adresse complète).
  const ready = () => {
    on = true;
    view();
    if (member === 'oui' && localStorage.getItem(MEMBER) !== 'oui') track('login');
    localStorage.setItem(MEMBER, member);
  };
  if (location.hostname !== 'wheres.coffee') return ready();
  document.head.appendChild(Object.assign(document.createElement('script'), { async: true, src: `https://www.googletagmanager.com/gtm.js?id=${GTM}`, onload: ready }));
}

/** Retirer son accord efface les cookies de mesure et recharge la page : Google n'y est plus. */
function choose(ok: boolean) {
  localStorage.setItem(KEY, JSON.stringify({ ok, at: Date.now() }));
  if (ok) return start();
  localStorage.removeItem(MEMBER);
  if (!w.dataLayer) return;
  for (const c of document.cookie.split('; ')) if (c.startsWith('_ga')) document.cookie = `${c.split('=')[0]}=; Max-Age=0; path=/; domain=.${location.hostname}`;
  location.reload();
}

export function initAnalytics() {
  if (choice()) start();
  const box = document.querySelector<HTMLElement>('[data-consent]')!;
  const ask = () => { box.hidden = choice() !== null; };
  // Une question à la fois : après le guide de première ouverture (app) ou l'introduction de l'Accueil, jamais par-dessus.
  const intro = (window as unknown as { __wcIntro?: { over?: boolean } }).__wcIntro, avant = document.documentElement.dataset.guide !== undefined ? 'wc:guide-end' : intro && !intro.over ? 'wc:intro-end' : null;
  if (avant) document.addEventListener(avant, ask, { once: true }); else ask();
  document.addEventListener('click', (e) => {
    const t = e.target as Element, set = t.closest<HTMLElement>('[data-consent-set]');
    if (set) { choose(set.dataset.consentSet === 'oui'); ask(); states(); return; }
    const go = t.closest<HTMLElement>('.go-there-menu a');
    if (go) track('directions', { method: go.dataset.app });
    else if (t.closest('[data-share]')) track('share');
  }, true);
  document.addEventListener('submit', (e) => {
    if ((e.target as HTMLFormElement).getAttribute('action')?.match(/^\/api\/shop\/(sticker|redeem)\//)) track('shop_redeem', { method: RegExp.$1 });
  });
  document.addEventListener('wc:visit', (e) => track('cafe_visit', { method: (e as CustomEvent<{ confirmed: boolean }>).detail?.confirmed ? 'sur_place' : 'notee' }));
  document.addEventListener('astro:after-swap', view);
  const states = () => document.querySelectorAll('[data-consent-state]').forEach((el) => { el.textContent = choice() === null ? 'Tu n’as pas encore choisi.' : choice() ? 'Tu as accepté.' : 'Tu as refusé.'; });
  mount('[data-consent-state]', states);
}
