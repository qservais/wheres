// Navigation d'app : l'en-tête, la barre, le scanner et les révélations restent en place, seul <main> change. ClientRouter (Astro) tient
// l'historique, les liens et les formulaires ; ce module décide d'où vient l'écran et comment il prend place.
// - Un écran quitté reste en mémoire, vivant (filtres, défilement, carte, photos) : y revenir ne demande ni réseau ni reconstruction.
// - Une action réussie (cookie wc_rev) périme les écrans : ils sont relus avant d'être montrés. Explorer et la carte, eux, reviennent tout
//   de suite et ne reçoivent que ce qui a changé.
// - Sans ce module, sans JavaScript, ou si quoi que ce soit ne correspond pas (autre compte, autre version du site) : vraie page.
// Diagnostic, mesures et retour arrière : docs/v2.1-navigation.md.
import { navigate, swapFunctions } from 'astro:transitions/client';
import { AHEAD, LIVE, NAV } from '../lib/nav';
import { drop } from './screen';

const TTL = 280_000; // sous les 300 s du cookie wc_rev
const KEEP = 8; // écrans gardés en mémoire
const HEAD = 'meta[name="description"], meta[name="robots"], meta[property], meta[name^="twitter"], link[rel="canonical"], script[type="application/ld+json"]';
const FIXED = '[data-carte], [data-tabbar], [data-year]'; // contenus en position fixe : un <main> déplacé les emporterait

type Screen = {
  url: string; main: HTMLElement; foot: Element | null; dock: Element | null; back: Element[]; current: string[];
  title: string; head: Element[]; sheets: string[]; html: string; seen: boolean; woffees: Element | null; secrets: string | null;
  y: number; epoch: number; at: number; used: number;
};

class Offline extends Error {}
const still = () => matchMedia('(prefers-reduced-motion: reduce)').matches;
const meta = (doc: Document, name: string) => doc.querySelector(`meta[name="${name}"]`)?.getAttribute('content');
const keyOf = (url: string | URL) => { const u = new URL(url, location.href); return u.pathname + u.search; };
const after = (node: Node, ref: Node) => ref.parentNode!.insertBefore(node, ref.nextSibling);
const rev = () => /(?:^|; )wc_rev=([^;]*)/.exec(document.cookie)?.[1] ?? '';

const screens = new Map<string, Screen>();
let epoch = 0, seen = rev();
/** Une action a-t-elle réussi depuis le dernier regard ? Le cookie s'efface au bout de cinq minutes : son absence ne dit rien. */
const acted = () => { const r = rev(); if (!r || r === seen) return false; seen = r; epoch++; return true; };
const fresh = (s: Screen, anyAge = false) => s.epoch === epoch && (anyAge || Date.now() - s.at < TTL);

// ── Feuilles de style ── Jamais retirées : celles d'un écran absent sont éteintes par leur feuille (WebKit relirait un <link> modifié).
const sheets = new Map<string, HTMLLinkElement | HTMLStyleElement>();
const sheetKey = (el: Element) => el.getAttribute('href') ?? el.getAttribute('data-vite-dev-id') ?? el.textContent ?? '';
const sheetsOf = (doc: Document) => [...doc.head.querySelectorAll<HTMLLinkElement | HTMLStyleElement>('link[rel="stylesheet"], style')];
const settled = (el: HTMLElement) => new Promise((ok) => { el.addEventListener('load', ok); el.addEventListener('error', ok); });

/** Tout ce que l'écran demande avant d'être utilisable : ses styles, ses scripts (sans élément à brancher, ils ne font rien encore). */
async function assets(doc: Document) {
  const wait: Promise<unknown>[] = [];
  for (const el of sheetsOf(doc)) {
    const key = sheetKey(el);
    if (sheets.has(key)) continue;
    const copy = document.importNode(el, true);
    sheets.set(key, copy);
    if (copy instanceof HTMLLinkElement) { copy.media = 'not all'; wait.push(settled(copy)); }
    document.head.appendChild(copy);
    if (copy instanceof HTMLStyleElement && copy.sheet) copy.sheet.media.mediaText = 'not all';
  }
  swapFunctions.deselectScripts(doc); // ceux qui ont déjà tourné ici
  for (const s of doc.querySelectorAll<HTMLScriptElement>('script[type="module"][src]')) {
    if (s.dataset.astroExec === '') continue;
    s.dataset.astroExec = '';
    const run = Object.assign(document.createElement('script'), { type: 'module', src: s.src });
    run.dataset.astroExec = '';
    wait.push(settled(run));
    document.head.appendChild(run);
  }
  await Promise.race([Promise.all(wait), new Promise((ok) => setTimeout(ok, 4000))]);
}

// ── Lecture ──
const describe = (doc: Document, url: string): Screen => {
  const dock = doc.querySelector('body > .dock'), back = dock?.querySelector('.back-tab');
  return {
    url, main: doc.querySelector('main')!, foot: doc.querySelector('body > footer'), dock,
    back: back ? [back, back.nextElementSibling!] : [],
    current: [...doc.querySelectorAll<HTMLAnchorElement>(':is(.site-header, body > .dock) a[aria-current]')].map((a) => a.pathname),
    title: doc.title, head: [...doc.head.querySelectorAll(HEAD)], sheets: sheetsOf(doc).map(sheetKey), html: '',
    woffees: doc.querySelector('[data-woffee-slot] a'), secrets: doc.getElementById('scc-unseen')?.textContent ?? null,
    y: 0, seen: false, epoch, at: Date.now(), used: Date.now(),
  };
};
/** Même version du site, même compte ? Sinon rien de ce qui est en mémoire ne vaut : vraie page. */
const ours = (doc: Document) => doc.querySelector('main') && ['astro-view-transitions-enabled', 'wc-build', 'wc-me'].every((n) => meta(doc, n) === meta(document, n));

const parse = (html: string) => {
  const doc = new DOMParser().parseFromString(html, 'text/html');
  doc.querySelectorAll('noscript').forEach((n) => n.remove()); // lus comme du contenu par DOMParser
  return doc;
};

async function read(href: string, ahead = false): Promise<Screen | null> {
  const at = Date.now(), asked = epoch;
  let res: Response, html: string;
  try {
    res = await fetch(href, { headers: { accept: 'text/html', [ahead ? AHEAD : NAV]: '1' } });
    if (!res.headers.get('content-type')?.startsWith('text/html') || (ahead && (!res.ok || res.redirected || res.headers.has(LIVE)))) return null;
    html = await res.text();
  } catch { throw new Offline(); }
  const doc = parse(html);
  if (!ours(doc)) return null;
  await assets(doc);
  const s = describe(doc, res.redirected ? res.url : href);
  return Object.assign(s, { at, epoch: asked, html: s.main.innerHTML });
}
// Un même écran demandé deux fois (doigt posé, puis relevé) n'est lu qu'une fois.
const reading = new Map<string, { asked: number; ahead: boolean; page: Promise<Screen | null> }>();
function readOnce(href: string, ahead = false) {
  const key = keyOf(href), had = reading.get(key);
  if (had && had.asked === epoch) return had.page;
  const page = read(href, ahead).finally(() => { if (reading.get(key)?.page === page) reading.delete(key); });
  reading.set(key, { asked: epoch, ahead, page });
  return page;
}

// ── Mémoire ──
let shown = Object.assign(describe(document, location.href), { seen: true }), busy = false;
for (const el of sheetsOf(document)) sheets.set(sheetKey(el), el);
const isList = (s: Screen) => s.main.querySelector<HTMLElement>('[data-keep]');

function forget(key: string) {
  const s = screens.get(key);
  screens.delete(key);
  if (s && s !== shown) drop(s.main);
}
function keep(s: Screen) {
  const key = keyOf(s.url);
  if (screens.get(key) !== s) forget(key);
  s.used = Date.now();
  screens.set(key, s);
  // Une seule carte à la fois (chacune tient un contexte WebGL), et les écrans les plus anciens s'en vont.
  if (s.main.querySelector('[data-carte]')) for (const [k, o] of screens) if (o !== s && o.main.querySelector('[data-carte]')) forget(k);
  const old = [...screens].filter(([, o]) => o !== s && o !== shown && !o.main.querySelector('[data-carte]')).sort((a, b) => a[1].used - b[1].used);
  for (const [k] of old.slice(0, Math.max(0, screens.size - KEEP))) forget(k);
}

/** Explorer et la carte gardent leur état : on n'y reporte que ce qui dépend du membre. Faux si la liste des cafés a changé. */
function sync(s: Screen, next: Screen) {
  const rows = (o: Screen) => new Map([...o.main.querySelectorAll<HTMLLIElement>('[data-keep] li[data-lat]')].map((li) => [li.dataset.id ?? li.dataset.slug!, li]));
  const mine = rows(s), theirs = rows(next);
  if (mine.size !== theirs.size || [...mine.keys()].some((k) => !theirs.has(k))) return false;
  for (const [k, li] of mine) {
    const from = theirs.get(k)!;
    for (const d of ['visited', 'tags', 'hours', 'addrs', 'likes', 'visites']) if (from.dataset[d] !== undefined) li.dataset[d] = from.dataset[d];
    if (from.dataset.hours === undefined) delete li.dataset.hours; // fermé pour un temps depuis
    for (const sel of ['.seen:not(.part)', '.status', '.st']) {
      const had = li.querySelector(sel), has = from.querySelector(sel);
      if (had && has) had.parentNode!.replaceChild(document.adoptNode(has), had);
      else if (had) had.remove();
      else if (has) { const ref = li.querySelector('.meta'); ref?.parentNode!.insertBefore(document.adoptNode(has), ref); }
    }
  }
  // Explorer, « Comme d’hab ? » : la suggestion dépend du membre et de l'heure. Celle du moment remplace celle qu'on avait, ou l'efface (un tampon vient d'être posé).
  // Comparée par sa clé (le téléphone a retouché le bloc : cœur, distance, heure), et laissée telle quelle si l'adresse relue porte un filtre : le serveur n'y calcule rien.
  const slot = s.main.querySelector('[data-dhab-slot]'), now = next.main.querySelector('[data-dhab-slot]'), dkey = (el: Element) => el.querySelector<HTMLElement>('[data-dhab]')?.dataset.key ?? '';
  if (slot && now && !/[?&](q|tag|nonvisites)=/.test(new URL(next.url, location.href).search) && dkey(slot) !== dkey(now)) (slot as unknown as { replaceChildren(...n: Node[]): void }).replaceChildren(...[...now.childNodes].map((n) => document.adoptNode(n)));
  // « À deux pas » (issue 194) : les adresses à visiter et les bons du moment remplacent ceux qu'on avait (bon utilisé, réglage coupé).
  const pres = s.main.querySelector<HTMLElement>('[data-pres]');
  if (pres) pres.dataset.pres = next.main.querySelector<HTMLElement>('[data-pres]')?.dataset.pres ?? '[]';
  Object.assign(s, { epoch: next.epoch, at: next.at });
  isList(s)!.dispatchEvent(new Event('wc:sync'));
  return true;
}
/** Range un écran lu en arrière-plan. Vrai si celui qu'on regarde doit être remplacé. */
function store(next: Screen) {
  const key = keyOf(next.url), had = screens.get(key) ?? (keyOf(shown.url) === key ? shown : undefined);
  if (had && isList(had) && sync(had, next)) return false;
  if (had?.html && had.html === next.html) { Object.assign(had, { epoch: next.epoch, at: next.at }); return false; }
  next.y = had?.y ?? 0;
  if (had === shown) return true;
  keep(next);
  return false;
}

/** Relit l'écran affiché et ne le remplace que si le serveur dit autre chose, et que personne n'est en train de s'en servir. */
let quiet: Screen | null = null;
async function refresh(s: Screen) {
  const inUse = () => shown !== s || busy || s.main.contains(document.activeElement) || document.querySelector('dialog[open], :popover-open');
  if (!isList(s) && inUse()) return;
  const next = await readOnce(s.url).catch(() => null);
  if (!next || shown !== s || busy || !store(next) || inUse()) return;
  next.y = scrollY; // il prend la place de celui qu'on lit
  quiet = next;
  navigate(location.href, { history: 'replace' });
}

// ── Mise en place ──
const scrolled = new Map<Element, [number, number]>(); // rubans et galeries : un élément sorti du document perd son défilement
document.addEventListener('scroll', (e) => { const el = e.target as Element; if (el instanceof HTMLElement) scrolled.set(el, [el.scrollLeft, el.scrollTop]); }, { capture: true, passive: true });

const dress = (keys: string[]) => { for (const [key, el] of sheets) { const m = el.sheet?.media, on = keys.includes(key); if (m && (m.mediaText !== 'not all') !== on) m.mediaText = on ? 'all' : 'not all'; } };

let dock: Element | null = shown.dock; // la barre du bas : une seule pour tous les écrans ; la fiche café apporte la sienne dans son <main>
function swap(next: Screen) {
  const prev = shown;
  letGo();
  document.querySelectorAll('.astro-route-announcer').forEach((n) => n.remove());
  if (next === prev) return;
  prev.y = scrollY;
  document.querySelectorAll<HTMLDialogElement>('dialog[open]').forEach((d) => d.close());
  document.querySelectorAll<HTMLElement>(':popover-open').forEach((p) => p.hidePopover());

  dress(next.sheets);
  document.title = next.title;
  prev.head.forEach((n) => n.remove());
  next.head = next.head.map((n) => document.head.appendChild(document.adoptNode(n)));

  next.main = document.adoptNode(next.main);
  prev.main.parentNode!.replaceChild(next.main, prev.main);
  prev.foot?.remove();
  if (next.foot) after((next.foot = document.adoptNode(next.foot)), next.main);
  dock?.querySelectorAll('.back-tab, .back-tab + script').forEach((n) => n.remove());
  if (next.dock) {
    if (!dock) dock = document.adoptNode(next.dock);
    else for (const n of next.back) dock.querySelector('.items')!.insertBefore(document.adoptNode(n), dock.querySelector('.items > ul'));
    dock.toggleAttribute('data-sub', next.back.length > 0 && !next.back[0].matches('.in-place')); // tour de quartier : le retour tient la case d'Explorer
    after(dock, next.foot ?? next.main);
  } else dock?.remove();
  for (const a of document.querySelectorAll<HTMLAnchorElement>(':is(.site-header, body > .dock) a[href]:not(.back-tab)')) {
    const on = !a.hash && next.current.includes(a.pathname); // la loupe mène à une ancre d'Explorer : une action, pas une rubrique
    on ? a.setAttribute('aria-current', 'page') : a.removeAttribute('aria-current');
    if (a.matches('.tab, .mtab')) a.classList.toggle('is-active', on);
  }
  // Écran qui revient : ses scripts « à chaque ouverture » rejouent (le libellé du retour dépend d'où l'on vient cette fois).
  for (const n of [next.main, ...next.back]) (n.parentElement ?? n).querySelectorAll<HTMLElement>('script[data-astro-rerun]').forEach((el) => delete el.dataset.astroExec);
  // Solde et stickers secrets : seulement d'une page lue depuis la dernière action, une fois.
  const slot = document.querySelector('[data-woffee-slot] a');
  if (slot && next.woffees && next.epoch === epoch) {
    slot.setAttribute('aria-label', next.woffees.getAttribute('aria-label')!);
    slot.querySelector('[data-woffee-balance]')!.textContent = next.woffees.querySelector('[data-woffee-balance]')!.textContent;
  }
  // App : la pastille de l'écran (WoffeePill) suit le bandeau masqué, qu'un tampon ou une page plus fraîche vient de mettre à jour.
  const pill = slot && next.main.querySelector('.wpill');
  if (pill) {
    const n = slot.querySelector('[data-woffee-balance]')!.textContent!; // un tampon n'écrit que le chiffre : le nom accessible en repart
    pill.querySelector('span')!.textContent = n;
    pill.setAttribute('aria-label', pill.getAttribute('aria-label')!.replace(/^\d+/, n));
  }
  if (next.secrets && next.secrets !== '[]') document.dispatchEvent(new CustomEvent('wc:unseen', { detail: JSON.parse(next.secrets) }));
  next.woffees = next.secrets = null;

  for (const [el, [x, y]] of scrolled) {
    if (next.main.contains(el)) { el.scrollLeft = x; el.scrollTop = y; }
    else if (!el.isConnected && ![...screens.values(), prev].some((s) => s.main.contains(el))) scrolled.delete(el);
  }
  // Un écran qui revient a déjà joué ses arrivées ; ses photos chargées en son absence n'ont pas prévenu l'en-tête (img-load.css).
  if (next.seen) next.main.getAnimations({ subtree: true }).forEach((a) => { try { a.finish(); } catch { /* en boucle : elle reprend */ } });
  next.main.querySelectorAll<HTMLImageElement>('img:not([data-ld])').forEach((i) => { if (i.complete && i.naturalWidth) i.dataset.ld = '0'; });
  next.seen = true;
  shown = next;
}

/** L'entrée du nouvel écran, déjà utilisable pendant qu'elle se joue : il monte (onglet), arrive de côté (sous-page), de l'autre au retour. Une feuille opaque qui se cale, jamais un fondu. */
function enter(s: Screen, back: boolean) {
  if (still() || s.main.querySelector(FIXED) || 'dechire' in root.dataset) return;
  const from = back ? '-24px 0' : s.back.length ? '24px 0' : '0 10px';
  s.main.animate([{ translate: from }, { translate: '0 0' }], { duration: 160, easing: 'cubic-bezier(.22, 1, .36, 1)' });
}

// ── Branchement ──
const TABS = ':is(.site-header, body > .dock) :is(.tab, .mtab):not(.back-tab)';
/** L'onglet mène à l'écran tel qu'on l'a laissé, filtres compris. */
const follow = () => { const u = new URL(shown.url); document.querySelectorAll<HTMLAnchorElement>(TABS).forEach((a) => { if (a.pathname === u.pathname) a.href = u.pathname + u.search; }); };
// Les filtres écrivent dans l'adresse : l'écran affiché suit la sienne (au retour, l'adresse a déjà changé quand on l'apprend).
const replaceState = history.replaceState;
history.replaceState = function (...args: Parameters<typeof replaceState>) {
  // Safari refuse plus de cent écritures en dix secondes : on ne réécrit pas ce qui y est déjà (Astro le fait deux fois par écran),
  // et un refus ne coûte qu'une position ou un filtre dans l'adresse, pas la navigation.
  const [state, , url] = args;
  if ((url && new URL(url, location.href).href !== location.href) || JSON.stringify(state) !== JSON.stringify(history.state)) {
    try { replaceState.apply(history, args); } catch (e) { if ((e as DOMException).name !== 'SecurityError') throw e; }
  }
  if (!busy) { shown.url = location.href; follow(); }
};

const root = document.documentElement;
// Page embarquée dans l'app V3 (app.css) : un lien vers une autre page est à l'app, qui pousse son écran et l'anime. Le routeur n'anime que ce qu'il
// mène lui-même : une vue de la même page, ou la suite d'un formulaire. Ni geste de retour, ni onglets lus d'avance.
const embedded = root.matches('[data-app][data-shell="native"]');
let chosen: { next: Screen; behind: Screen | null; tab: boolean; back: boolean; silent: boolean; post: boolean } | null = null;
let swiped = false, slow = 0, count = 0, day = new Date().toDateString();
addEventListener('popstate', (e) => { swiped = pull !== null || (e as PopStateEvent & { hasUAVisualTransition?: boolean }).hasUAVisualTransition === true; }, true); // Safari a déjà animé son geste
const rest = () => {
  clearTimeout(slow);
  letGo();
  delete root.dataset.loading;
  document.querySelectorAll<HTMLElement>('[data-going]').forEach((el) => delete el.dataset.going); // lien resté « appuyé » (native.ts)
  busy = false;
};
let dit = 0;
const HORS = 'Hors ligne : tu vois la dernière page gardée.';
/** L'avis repart de lui-même : il laisse la page à celui qui veut réessayer. */
const say = (text: string) => {
  const n = document.querySelector<HTMLElement>('[data-net]');
  clearTimeout(dit);
  if (!n) return;
  // Hors ligne, bandeau à l'écran : c'est lui qui répond. Deux messages l'un sur l'autre couvriraient la ville.
  const b = document.querySelector<HTMLElement>('[data-hors]');
  if (b && 'refus' in b.dataset) { delete b.dataset.refus; if ('on' in b.dataset) b.firstElementChild!.textContent = HORS; }
  // Lisible en entier (8 px de marge au-dessus des mots) : ni passé sous l'en-tête, ni couvert par un plein écran, ni à moitié sorti par le défilement.
  const r = b?.firstElementChild!.getBoundingClientRect(), vu = !!b && 'on' in b.dataset && r!.top >= -8 && b.contains(document.elementFromPoint(innerWidth / 2, r!.top + r!.height / 2));
  if (text && b && vu) {
    b.dataset.refus = ''; b.firstElementChild!.textContent = text; n.textContent = '';
    dit = window.setTimeout(() => say(''), 7000);
    return;
  }
  delete n.dataset.part; n.textContent = text;
  if (text) dit = window.setTimeout(() => { n.dataset.part = ''; dit = window.setTimeout(() => { n.textContent = ''; delete n.dataset.part; }, 300); }, 7000);
};

// Le bandeau « Hors ligne » : dans la page, il pousse l'écran gardé au lieu de le couvrir, et repart au retour du réseau.
const hors = () => {
  const b = document.querySelector<HTMLElement>('[data-hors]'), on = !navigator.onLine;
  if (!b || on === 'on' in b.dataset) return;
  if (on) b.firstElementChild!.textContent = HORS;
  b.toggleAttribute('data-on', on); delete b.dataset.refus;
  window.setTimeout(() => { if (!('on' in b.dataset)) b.firstElementChild!.textContent = ''; document.dispatchEvent(new Event('wc:hors')); }, 300);
};
addEventListener('online', hors);
addEventListener('offline', hors);
document.addEventListener('astro:after-swap', hors);
hors();

document.addEventListener('astro:before-preparation', (e) => {
  acted();
  const instead = busy; // un autre écran arrivait encore
  if (!busy) { for (const [k, s] of screens) if (s === shown) screens.delete(k); keep(shown); }
  busy = true;
  const post = e.formData, traverse = e.navigationType === 'traverse', given = quiet, nav = ++count;
  quiet = null;
  const tab = Boolean(e.sourceElement?.matches(TABS)), back = traverse && e.direction === 'back';
  clearTimeout(slow);
  say('');
  slow = window.setTimeout(() => { root.dataset.loading = ''; }, 350);
  // Abandonné sans successeur (une ancre touchée pendant l'attente) : plus rien n'arrive.
  e.signal.addEventListener('abort', () => queueMicrotask(() => { if (nav === count) rest(); }));
  const wholePage = () => { e.preventDefault(); busy = false; };
  const stay = (err: unknown, why = 'Pas de connexion. Réessaie dans un instant.'): never => {
    rest();
    say(why);
    document.dispatchEvent(new Event('wc:stay'));
    throw err;
  };

  // Après un envoi, jamais `wholePage` : elle rouvrirait l'adresse de l'API.
  const leave = (url: string): never => { rest(); location.assign(url); throw new Offline(); };

  e.loader = async () => {
    const key = keyOf(e.to);
    let next = given ?? undefined, behind: Screen | null = null;
    if (post) {
      const res = await fetch(e.to.href, { method: 'POST', body: post, headers: { accept: 'text/html' }, signal: e.signal }).catch(() => null);
      if (e.signal.aborted) return;
      if (!res) return stay(new Offline());
      const text = await res.text();
      acted();
      if (!res.headers.get('content-type')?.startsWith('text/html')) return res.ok ? leave(shown.url) : stay(new Offline(), text.slice(0, 160) || undefined);
      const doc = parse(text);
      if (!res.redirected || !ours(doc)) leave(res.redirected ? res.url : shown.url); // session terminée : la page de connexion
      await assets(doc);
      e.to = new URL(res.url);
      next = describe(doc, res.url);
      next.html = next.main.innerHTML;
    } else if (!next && (traverse || (instead && fresh(shown))) && key === keyOf(shown.url)) next = shown; // « Y aller » a sa propre entrée d'historique, ou l'on se ravise : même écran
    else if (!next) {
      // Un QR scanné (?scan=1) ou un café choisi par le tampon (?tampon=1) ouvre sa feuille à chaque fois, sauf au retour arrière ; un lien vers la page où l'on est la relit.
      const had = e.to.searchParams.has('scan') || (!traverse && e.to.searchParams.has('tampon')) ? undefined : screens.get(key), here = had === shown;
      if (had && !here) {
        if (fresh(had, traverse)) next = had;
        else if (isList(had) || had.epoch === epoch) {
          // Une action a eu lieu depuis (un tampon, peut-être) : la suggestion « Comme d’hab ? » gardée ne se remontre pas, la relecture la repose s'il y a lieu.
          if (had.epoch !== epoch) { const dhab = had.main.querySelector('[data-dhab-slot]'); if (dhab) dhab.innerHTML = ''; const pres = had.main.querySelector<HTMLElement>('[data-pres]'); if (pres) pres.dataset.pres = '[]'; } // « À deux pas » aussi : un bon vient peut-être d'être utilisé
          next = behind = had; // montré tout de suite, relu derrière
        }
      }
      if (!next) try {
        const early = reading.get(key);
        next = (early?.asked === epoch && await early.page.catch(() => null)) || undefined;
        // Lu d'avance puis raté, ou refusé (quelque chose à annoncer une fois) : on l'ouvre pour de vrai.
        next ??= await readOnce(e.to.href) ?? undefined;
      } catch (err) {
        if (e.signal.aborted) return;
        if (had && !here) next = had; // hors ligne : un écran d'il y a dix minutes vaut mieux que rien
        else if (traverse) return wholePage(); // l'adresse a déjà changé
        else stay(err);
      }
    }
    if (e.signal.aborted) return;
    if (!next) return wholePage();
    if (keyOf(next.url) !== key) { const at = new URL(next.url); at.hash = e.to.hash; e.to = at; } // redirigé
    chosen = { next, behind, tab, back, silent: Boolean(given), post: Boolean(post) };
    e.newDocument = document;
  };
});
// Resté sur place faute de réseau : c'est déjà dit à l'écran.
addEventListener('unhandledrejection', (e: PromiseRejectionEvent) => { if (e.reason instanceof Offline) e.preventDefault(); });

let from = '';
document.addEventListener('astro:before-swap', (e) => {
  const { next, back, silent, post } = chosen!;
  Object.assign(window, { __wcInside: true }); // l'intro (Intro.astro) ne joue qu'à l'ouverture du site
  e.swap = () => {
    from = shown.url;
    const mine = !embedded || post || new URL(next.url).pathname === new URL(from).pathname;
    const same = next === shown;
    swap(next);
    keep(next);
    if (!same && !silent && !swiped && mine) enter(next, back);
    swiped = false;
  };
});
document.addEventListener('astro:after-swap', () => {
  const { behind, tab, silent } = chosen!;
  rest();
  shown.url = location.href;
  since = performance.now();
  // La vraie provenance, pour le libellé du retour (context-back.js) : le référent du document, lui, ne bouge plus.
  if (!silent && history.state && !('from' in history.state) && keyOf(from) !== keyOf(shown.url)) history.replaceState({ ...history.state, from }, '');
  follow();
  if ((tab || silent) && !location.hash) scrollTo({ top: shown.y, behavior: 'instant' });
  const today = new Date().toDateString();
  if (behind || today !== day) { day = today; refresh(shown); } // app restée ouverte la nuit : la page vue du jour compte
  if (timer) later();
});

// ── Retour au doigt ── iPhone : la coque suit le doigt depuis le bord gauche (CapacitorView.swift). L'écran glisse et découvre le précédent ;
// l'en-tête et la barre ne bougent pas. `left`, pas `translate` : il emporterait la barre fixe de la fiche café.
let pull: { main: HTMLElement; under: HTMLElement | null; behind: HTMLElement | null; go: () => void } | null = null;
function grab() {
  const link = document.querySelector<HTMLAnchorElement>('[data-context-back]'), cameFrom: string | undefined = history.state?.from;
  const onTab = [...document.querySelectorAll<HTMLAnchorElement>(TABS)].some((a) => a.pathname === location.pathname);
  if (embedded || pull || busy || !(link || (cameFrom && !onTab)) || document.querySelector('dialog[open], :popover-open')) return;
  const { main } = shown, go = () => (link ? link.click() : history.back());
  pull = { main, under: null, behind: null, go };
  if (still()) return;
  const to = link && !link.onclick ? link.href : cameFrom, prev = to ? screens.get(keyOf(to)) : undefined;
  const held = pull, under = (held.under = document.createElement('div'));
  under.className = 'wc-under';
  under.inert = true;
  // shortcut: la carte et une autre fiche ne se voient pas dessous (contenu fixe, WebGL), seulement le papier ; à revoir si ça se remarque.
  if (prev && prev !== shown && !prev.main.querySelector(FIXED)) {
    const copy = (held.behind = prev.main.cloneNode(true) as HTMLElement), real = [...prev.main.querySelectorAll('*')], twins = [...copy.querySelectorAll('*')];
    copy.querySelectorAll<HTMLElement>('[data-going]').forEach((el) => delete el.dataset.going);
    copy.style.marginTop = `${main.getBoundingClientRect().top + scrollY - prev.y}px`;
    under.appendChild(copy);
    dress([...shown.sheets, ...prev.sheets]);
    document.body.appendChild(under);
    for (const [el, [x, y]] of scrolled) { const twin = twins[real.indexOf(el)]; if (twin) { twin.scrollLeft = x; twin.scrollTop = y; } }
  } else document.body.appendChild(under);
  root.dataset.pulling = '';
}
function drag(x: number) {
  if (!pull?.under) return;
  pull.main.style.left = `${Math.max(0, x)}px`;
  if (pull.behind) pull.behind.style.translate = `${(Math.min(1, x / innerWidth) - 1) * 25}% 0`;
}
/** Tout remettre en place : écran suivant posé, geste abandonné, ou retour impossible. */
function letGo() {
  if (!pull) return;
  const { main, under } = pull;
  pull = null;
  main.getAnimations().forEach((a) => a.cancel());
  main.style.left = '';
  if (!under) return;
  under.remove();
  delete root.dataset.pulling;
  dress(shown.sheets);
}
async function release(leave: boolean) {
  const held = pull;
  if (!held) return;
  if (held.under) {
    const motion = { duration: 200, easing: 'cubic-bezier(.22, 1, .36, 1)', fill: 'forwards' as const };
    held.behind?.animate({ translate: leave ? '0 0' : '-25% 0' }, motion);
    await held.main.animate({ left: leave ? `${innerWidth}px` : '0px' }, motion).finished.catch(() => {});
  }
  if (pull !== held) return;
  if (!leave) return letGo();
  swiped = true; // le geste a déjà montré l'arrivée
  held.go();
  setTimeout(() => { if (pull === held && !busy) letGo(); }, 1000); // rien ne vient : on ne reste pas sur un écran vide
}
document.addEventListener('wc:swipe', (e) => {
  const { phase, x, speed } = (e as CustomEvent<{ phase: 'start' | 'move' | 'end' | 'cancel'; x: number; speed: number }>).detail;
  if (phase === 'start') grab();
  if (phase === 'start' || phase === 'move') drag(x);
  else release(phase === 'end' && speed > -100 && (x > innerWidth * .35 || speed > 500));
});
addEventListener('pagehide', letGo);

// ── Lecture d'avance ── Le doigt se pose : la page part 50 à 100 ms avant le clic. Au calme, les onglets sont lus une fois.
let since = 0, timer = 0;
const thrifty = () => { const c = (navigator as Navigator & { connection?: { saveData?: boolean; effectiveType?: string } }).connection; return c?.saveData || /2g/.test(c?.effectiveType ?? ''); };
const skip = (key: string) => { const s = screens.get(key); return key === keyOf(shown.url) || (s && (fresh(s) || (isList(s) && s.epoch === epoch))) || reading.get(key)?.asked === epoch; };
const peek = async (href: string) => { const s = await readOnce(href, true).catch(() => null); if (s && fresh(s)) store(s); return s; };

async function prepare() {
  if (embedded || thrifty() || !matchMedia('(max-width: 63.99rem)').matches) return; // la barre du bas ; sur ordinateur, le survol suffit
  for (const href of new Set([...document.querySelectorAll<HTMLAnchorElement>('body > .dock .tab:not(.back-tab)')].map((a) => a.href))) {
    if (document.hidden || busy) return;
    if (skip(keyOf(href))) continue;
    const s = await peek(href);
    // Ses premières images : les autres sont en loading=lazy.
    if (s) for (const i of [...s.main.querySelectorAll<HTMLImageElement>('img:not([loading="lazy"])')].slice(0, 8)) Object.assign(new Image(), { sizes: i.sizes, srcset: i.srcset, src: i.getAttribute('src') ?? '' });
  }
}
function later(ms = 400) { clearTimeout(timer); timer = window.setTimeout(prepare, ms); } // après la page elle-même : ses photos passent d'abord

const early = (e: Event) => {
  const a = (e.target as Element).closest?.<HTMLAnchorElement>('a[href]');
  if (!a || a.origin !== location.origin || a.target || a.matches('[download], [rel~="nofollow"], [data-astro-reload], [data-context-back]') || /^\/(api|media)\//.test(a.pathname) || skip(keyOf(a.href))) return;
  peek(a.href);
};
document.addEventListener('pointerdown', (e) => { if (e.isPrimary && e.button === 0) early(e); }, { passive: true });
let hover = 0;
document.addEventListener('pointerover', (e) => { clearTimeout(hover); if (e.pointerType === 'mouse' && !thrifty()) hover = window.setTimeout(early, 80, e); }, { passive: true });

if (document.readyState === 'complete') later(); else addEventListener('load', () => later(), { once: true });
// Une action réussie périme tout. Partie avant que cet écran ne s'affiche, elle le concerne aussi : on le relit.
new PerformanceObserver((list) => {
  if (!acted()) return;
  later(800);
  if (list.getEntries().some((r) => r.name.includes('/api/') && r.startTime < since)) refresh(shown);
}).observe({ type: 'resource' });
document.addEventListener('wc:relire', () => { reading.delete(keyOf(shown.url)); refresh(shown); }); // l'écran sait que ce qu'il dit vient de finir (scripts/accueil.ts)
let hiddenAt = 0;
document.addEventListener('visibilitychange', () => {
  if (document.hidden) { hiddenAt = Date.now(); return; }
  if (!hiddenAt) return;
  // Longue absence : un autre onglet a pu agir sans qu'on le sache.
  if (Date.now() - hiddenAt > TTL) { epoch++; refresh(shown); }
  later();
});
// Nouvelle version en ligne pendant que l'app restait ouverte : un morceau de l'ancienne manque, la page se recharge.
// Jamais deux fois de suite, ni hors ligne : l'écran dit alors lui-même ce qui manque.
addEventListener('vite:preloadError', () => { if (navigator.onLine && performance.now() > 60_000) location.reload(); });
// Fichiers et photos servis par l'API : le navigateur les ouvre, pas le routeur.
document.addEventListener('click', (e) => { const a = (e.target as Element).closest?.<HTMLAnchorElement>('a[href]'); if (a && /^\/(api|media)\//.test(a.pathname)) a.dataset.astroReload = ''; }, true);
