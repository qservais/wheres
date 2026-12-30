// Filtrage en direct d'une liste de cafés (Explorer, page ville, carte) à partir du composant Filters.
// État (recherche, filtres) dans l'URL via replaceState : le retour depuis une fiche le retrouve. Jamais de position dans l'URL.
export type FilterState = { q: string; tags: string[]; unvisited: boolean };

export const fold = (s: string) => s.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase().trim();

/** Une adresse (un café) : tags, texte plié, visitée. */
export type Addr = { tags: string[]; text: string; visited: boolean };

/** Filtre évalué adresse par adresse : jamais de AND entre deux adresses d'une même enseigne. */
export const addrMatches = (a: Addr, s: FilterState) =>
  s.tags.every((x) => a.tags.includes(x)) && (!s.q || a.text.includes(s.q)) && (!s.unvisited || !a.visited);

/** Adresses d'une ligne : `data-addrs` (enseigne multi-adresses, JSON) ou les data-* d'un café seul. */
export const addrsOf = (li: HTMLElement): Addr[] => li.dataset.addrs
  ? JSON.parse(li.dataset.addrs)
  : [{ tags: (li.dataset.tags ?? '').split(' '), text: li.dataset.text ?? '', visited: li.dataset.visited === '1' }];

/** « 37 cafés » : chaque adresse est un café. Le nombre de lignes (une par enseigne) reste un détail d'affichage, on ne le dit pas. */
export const countLabel = (cafes: number, _entries?: number) => `${cafes} café${cafes > 1 ? 's' : ''}`;

export function matches(li: HTMLElement, s: FilterState) {
  const addrs = addrsOf(li);
  const n = addrs.filter((a) => addrMatches(a, s)).length;
  // « 1/2 adresses » quand le filtre n'en garde qu'une partie.
  const out = li.querySelector<HTMLElement>('[data-addr-match]');
  if (out) { out.hidden = n === 0 || n === addrs.length; out.textContent = `${n}/${addrs.length} adresses`; }
  return n > 0;
}

const FOLD = { duration: 300, easing: 'cubic-bezier(0.22, 1, 0.36, 1)' }; // --ease-out

/** Une ligne filtrée se replie (hauteur vers 0, bord net) et celle qui revient se déplie, comme les rubriques de la carte des prix.
 *  `hidden` reste la vérité, posé tout de suite ; le `display` en ligne ne fait que garder la ligne à l'écran le temps de se replier. */
function foldRow(el: HTMLElement, hide: boolean) {
  const from = el.offsetHeight; // pleine, nulle (ligne cachée) ou en cours de mouvement
  el.getAnimations().forEach((a) => a.cancel());
  if (hide) el.style.display = getComputedStyle(el).display;
  el.hidden = hide;
  el.style.overflow = 'clip';
  const to = hide ? 0 : el.offsetHeight;
  el.animate({ height: [`${from}px`, `${to}px`] }, FOLD)
    .finished.then(() => { el.style.display = el.style.overflow = ''; }, () => {}); // annulée : le repli suivant a repris la main
}

/** Même repliée à 0, une ligne garde son filet (le `gap` de la liste) tant qu'elle est affichée : les lignes du dessous sauteraient
 *  d'autant de pixels à la fin. La première ligne en place après elles rattrape ce décalage en marge, au même rythme ;
 *  après la dernière, c'est la liste elle-même. */
function settle(list: HTMLElement, moved: Map<Element, boolean>) {
  const gap = parseFloat(getComputedStyle(list).rowGap) || 0;
  let out = 0, back = 0;
  for (const li of list.children) {
    if (moved.has(li)) moved.get(li) ? out++ : back++;
    else if (!(li as HTMLElement).hidden) {
      if (out || back) li.animate({ marginTop: [`${-back * gap}px`, `${-out * gap}px`] }, FOLD);
      out = back = 0;
    }
  }
  if (out || back) list.animate({ marginBottom: [`${-back * gap}px`, `${-out * gap}px`] }, FOLD);
}

const OPEN = 'inset(0)', SHUT = 'inset(0 0 100% 0)';
type Was = { r: DOMRect; clip: string; display: string };
const snapshot = (el: HTMLElement): Was => { const c = getComputedStyle(el); return { r: el.getBoundingClientRect(), clip: c.clipPath, display: c.display }; };

/** Plusieurs colonnes, ruban et liste de la carte : replier une hauteur n'y fait monter personne. Même geste, autrement : la carte qui sort
 *  se replie sur place (son bord du bas monte, net), sortie du flux ; celles qui restent glissent jusqu'à leur nouvelle case ; celle qui
 *  revient se déplie. La liste suit en hauteur. `was` : l'état d'avant, mouvement en cours compris. */
function glide(list: HTMLElement, items: HTMLElement[], was: Map<HTMLElement, Was>, h0: number) {
  // Seules les cartes qui passent par l'écran bougent : trente cartes à photo animées ensemble, c'est 150 ms de gel dans Safari (mesuré).
  const seen = (r: DOMRect) => r.bottom > 0 && r.top < innerHeight && r.right > 0 && r.left < innerWidth;
  const live = items.filter((li) => !li.hidden || seen(was.get(li)!.r));
  for (const li of live) {
    const w = was.get(li)!;
    li.getAnimations().forEach((a) => a.cancel());
    // Hors du flux, la carte qui sort ne retient plus le défilement aimanté du ruban.
    li.style.cssText = li.hidden ? `display:${w.display};position:absolute;inset:0 auto auto 0;width:${w.r.width}px;height:${w.r.height}px;margin:0;scroll-snap-align:none` : '';
  }
  list.getAnimations().forEach((a) => a.cancel());
  // La carte sortie du flux reste accrochée à la liste : elle descend avec elle quand « 1 filtre actif » se déplie au-dessus.
  // Ruban aimanté : le navigateur suivrait les cartes en mouvement et ferait défiler le ruban sous elles ; l'aimant revient à la fin.
  // Elle coupe net ce qui dépasse pendant que sa hauteur change (sauf si elle défile déjà : ruban, liste de la carte).
  const ls = getComputedStyle(list);
  list.style.cssText = `scroll-snap-type:none${ls.position === 'static' ? ';position:relative;inset:auto' : ''}${ls.overflow === 'visible' ? ';overflow:clip' : ''}`;
  const now = live.map((li) => li.getBoundingClientRect()), h1 = list.offsetHeight;
  live.forEach((li, i) => {
    if (!li.hidden && !seen(was.get(li)!.r) && !seen(now[i])) return;
    const w = was.get(li)!, dx = w.r.left - now[i].left, dy = w.r.top - now[i].top, from = `${dx}px ${dy}px`;
    const clip = w.clip !== 'none' ? w.clip : w.r.width ? OPEN : SHUT;
    const frames: PropertyIndexedKeyframes = li.hidden
      ? { translate: [from, from], clipPath: [clip, SHUT] }
      : { ...(w.r.width && (dx || dy) ? { translate: [from, '0 0'] } : {}), ...(clip !== OPEN ? { clipPath: [clip, OPEN] } : {}) };
    // WebKit : un glissement fini sans `fill` laisse la carte une image à sa position du début (mesuré) ; on le tient jusqu'au bout, puis on l'annule.
    if (Object.keys(frames).length) li.animate(frames, { ...FOLD, fill: 'forwards' }).finished.then((a) => { a.cancel(); li.style.cssText = ''; }, () => {});
  });
  // Hauteur inchangée (ruban, liste de la carte) : une animation vide, pour rendre la liste à ses styles au même moment.
  list.animate(h1 !== h0 ? { height: [`${h0}px`, `${h1}px`] } : {}, FOLD).finished.then(() => { list.style.cssText = ''; }, () => {});
}

/** Bloc « aucun café » : il se découvre et se recouvre par le même bord net, au lieu de surgir sur les cartes qui se replient. */
function wipe(el: HTMLElement, hide: boolean) {
  el.getAnimations().forEach((a) => a.cancel());
  if (hide) el.style.display = getComputedStyle(el).display;
  el.hidden = hide;
  el.animate({ clipPath: hide ? [OPEN, SHUT] : [SHUT, OPEN] }, FOLD).finished.then(() => { el.style.display = ''; }, () => {});
}

export function initCafeFilter(root: HTMLElement, items: HTMLElement[], onChange?: (s: FilterState, shown: HTMLElement[], synced: boolean) => void) {
  const form = root.querySelector<HTMLFormElement>('[data-filters]')!;
  const input = form.querySelector<HTMLInputElement>('input[name="q"]');
  const chips = [...form.querySelectorAll<HTMLButtonElement>('[data-filter]')];
  const count = root.querySelector<HTMLElement>('[data-count]');
  const empty = root.querySelector<HTMLElement>('[data-empty]');
  const active = form.querySelector<HTMLElement>('[data-active]')!;
  const activeN = form.querySelector<HTMLElement>('[data-active-n]')!;
  const badge = form.querySelector<HTMLElement>('[data-pick-n]')!;
  const ok = form.querySelector<HTMLElement>('[data-pick-ok]')!;
  // Les champs cachés servent au parcours sans JS ; ici l'état vient des boutons.
  form.querySelectorAll('input[type="hidden"]').forEach((el) => el.remove());

  /** Le mot tapé nomme exactement un filtre (« matcha », `data-envie`) : on applique ce filtre, pas une recherche de texte qui ne trouverait rien. */
  const named = () => { const q = fold(input?.value ?? '').replace(/\s+/g, ' '); return q ? chips.find((c) => c.dataset.envie?.split('|').includes(q)) : undefined; };
  /** Le mot devient sa pastille : elle se coche, le champ se vide. Renvoie la pastille. */
  const commit = () => { const c = named(); if (c) { c.setAttribute('aria-pressed', 'true'); input!.value = ''; input!.dispatchEvent(new Event('input', { bubbles: true })); } return c; };
  const state = (): FilterState => {
    const envie = named(), on = (c: HTMLElement) => c === envie || c.getAttribute('aria-pressed') === 'true';
    return {
      q: envie ? '' : fold(input?.value ?? ''),
      tags: chips.filter((c) => c.dataset.filter !== 'nonvisites' && on(c)).map((c) => c.dataset.filter!),
      unvisited: chips.some((c) => c.dataset.filter === 'nonvisites' && on(c)),
    };
  };

  /** Le sélecteur suit la liste : à côté de chaque choix, ce qu'il laisserait en plus des filtres et de la recherche en cours. Un choix sans café ne se coche pas. */
  function facets(s: FilterState) {
    const all = items.flatMap(addrsOf); // relu : une visite a pu changer une adresse entre-temps (wc:sync)
    const left = (f: FilterState) => all.filter((a) => addrMatches(a, f)).length;
    for (const c of chips) {
      const f = c.dataset.filter!, n = left(f === 'nonvisites' ? { ...s, unvisited: true } : { ...s, tags: [...s.tags, f] });
      c.querySelector('[data-opt-n]')!.textContent = String(n);
      // « Ouvert maintenant » d'Explorer reste cochable à zéro tant que la sélection existe : la liste vide dit alors quand elle rouvre.
      c.disabled = n === 0 && c.getAttribute('aria-pressed') !== 'true' && !('quick' in c.dataset && left(s) > 0);
    }
    const n = left(s), on = chips.filter((c) => !('quick' in c.dataset) && c.getAttribute('aria-pressed') === 'true').length;
    ok.textContent = n ? `Voir ${countLabel(n)}` : 'Aucun café';
    badge.textContent = String(on || '');
    badge.hidden = on === 0;
    badge.parentElement!.classList.toggle('on', on > 0);
  }

  /** `synced` : la liste a changé toute seule (heure, visite), personne n'a touché au filtre. */
  function apply(synced = false) {
    const s = state();
    facets(s);
    // Une ligne occupe toute la largeur (grille à une colonne : Explorer et page ville sur téléphone) : elle se replie, foldRow().
    // Plusieurs colonnes, ruban ou liste de la carte : glide(). Mouvement réduit : changement net.
    const list = items[0]?.parentElement;
    const motion = root.isConnected && Boolean(list) && !matchMedia('(prefers-reduced-motion: reduce)').matches;
    const rows = motion && /^[\d.]+px$/.test(getComputedStyle(list!).gridTemplateColumns);
    const n = s.tags.length + (s.unvisited ? 1 : 0);
    // La ligne « n filtres actifs » se déplie avec le même geste, sinon elle pousse la liste d'un coup pendant que les cartes bougent.
    // Avant de toucher à la liste : mesurer cette ligne ne coûte alors presque rien, et à sa première image elle n'a encore poussé personne.
    const idle = n === 0 && !s.q;
    if (idle !== active.hidden) { if (motion) { foldRow(active, idle); settle(form, new Map([[active, idle]])); } else active.hidden = idle; }
    const was = motion && !rows ? new Map(items.map((li) => [li, snapshot(li)])) : null, h0 = list?.offsetHeight ?? 0;
    const moved = new Map<Element, boolean>();
    const shown = items.filter((li) => {
      const hide = !matches(li, s);
      if (hide !== li.hidden) { moved.set(li, hide); rows ? foldRow(li, hide) : (li.hidden = hide); }
      return !hide;
    });
    if (rows && moved.size) settle(list!, moved);
    if (empty && empty.hidden !== shown.length > 0) motion ? wipe(empty, shown.length > 0) : (empty.hidden = shown.length > 0);
    if (count) count.textContent = countLabel(shown.reduce((n, li) => n + addrsOf(li).filter((a) => addrMatches(a, s)).length, 0), shown.length) + (count.dataset.suffix ?? '');
    activeN.textContent = chips.filter((c) => c.getAttribute('aria-pressed') === 'true').map((c) => c.dataset.label).join(', ') || 'Recherche en cours';
    const params = new URLSearchParams();
    const had = new URLSearchParams(location.search), tri = had.get('tri'), ville = had.get('ville') ?? root.dataset.villeParam; // ni le tri ni la ville ne sont des filtres : ils restent
    if (s.q) params.set('q', input!.value.trim()); // un mot qui nomme un filtre part en `tag`, comme la pastille
    for (const t of s.tags) params.append('tag', t);
    if (s.unvisited) params.set('nonvisites', '1');
    if (tri) params.set('tri', tri);
    if (ville && (had.has('ville') || params.size)) params.set('ville', ville); // une adresse nue le reste tant que rien n'est choisi
    const qs = params.toString();
    if (root.isConnected) history.replaceState(history.state, '', `${location.pathname}${qs ? `?${qs}` : ''}${location.hash}`);
    // « Voir sur la carte » garde les filtres (la carte ne cherche pas par texte).
    params.delete('q'); params.delete('tri');
    if (ville) params.set('ville', ville);
    root.querySelectorAll<HTMLAnchorElement>('[data-to-map]').forEach((a) => {
      const u = new URL(a.href); u.search = params.toString(); a.href = `${u.pathname}${u.search}`;
    });
    onChange?.(s, shown, synced);
    if (was) glide(list!, items, was, h0); // après onChange : la carte y recale le défilement du ruban
  }

  form.addEventListener('click', (e) => {
    const b = (e.target as HTMLElement).closest<HTMLButtonElement>('button[name="toggle"]');
    if (!b) return;
    e.preventDefault();
    if (b.value === 'tout') {
      chips.forEach((c) => c.setAttribute('aria-pressed', 'false'));
      if (input) { input.value = ''; input.dispatchEvent(new Event('input', { bubbles: true })); } // la croix du champ se cache
      apply();
      if (!b.closest('[data-pick]')) input?.focus(); // dans la feuille, elle reste ouverte et garde le focus
      return;
    }
    // Un mot qui nomme un filtre attend encore dans le champ : il devient sa pastille avant qu'on y touche, sinon elle paraîtrait décochée et ne s'enlèverait plus.
    if (commit() !== b) b.setAttribute('aria-pressed', String(b.getAttribute('aria-pressed') !== 'true'));
    apply();
  });
  // Bouton « Effacer les filtres » hors du formulaire (état 0 résultat).
  root.querySelectorAll<HTMLElement>('[data-clear-all]').forEach((el) => el.addEventListener('click', (e) => {
    e.preventDefault(); form.querySelector<HTMLButtonElement>('[data-clear]')!.click();
  }));
  let t: number | undefined;
  input?.addEventListener('input', () => { clearTimeout(t); t = window.setTimeout(() => apply(), 150); });
  form.addEventListener('submit', (e) => {
    e.preventDefault();
    // Entrée (ou la suggestion) sur un mot qui nomme un filtre : la pastille se coche et le champ se vide, il ne reste aucun mot à retirer.
    commit(); clearTimeout(t); apply();
  });

  facets(state());
  // Le routeur vient de reporter mes visites et les cafés ouverts ce jour : seuls ces filtres en dépendent.
  root.addEventListener('wc:sync', () => { if (state().unvisited || state().tags.some((t) => t === 'ouvert' || t === 'maintenant' || t === 'demain')) apply(true); else facets(state()); });
  return { apply, state };
}
