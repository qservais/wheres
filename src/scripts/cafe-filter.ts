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

/** « 38 cafés · 34 enseignes » : chaque adresse est un café ; le second compte n'apparaît que s'il diffère. */
export const countLabel = (cafes: number, entries: number) =>
  `${cafes} café${cafes > 1 ? 's' : ''}${entries !== cafes ? ` · ${entries} enseigne${entries > 1 ? 's' : ''}` : ''}`;

export function matches(li: HTMLElement, s: FilterState) {
  const addrs = addrsOf(li);
  const n = addrs.filter((a) => addrMatches(a, s)).length;
  // « 1/2 adresses » quand le filtre n'en garde qu'une partie.
  const out = li.querySelector<HTMLElement>('[data-addr-match]');
  if (out) { out.hidden = n === 0 || n === addrs.length; out.textContent = `${n}/${addrs.length} adresses`; }
  return n > 0;
}

export function initCafeFilter(root: HTMLElement, items: HTMLElement[], onChange?: (s: FilterState, shown: HTMLElement[]) => void) {
  const form = root.querySelector<HTMLFormElement>('[data-filters]')!;
  const input = form.querySelector<HTMLInputElement>('input[name="q"]');
  const chips = [...form.querySelectorAll<HTMLButtonElement>('[data-filter]')];
  const count = root.querySelector<HTMLElement>('[data-count]');
  const empty = root.querySelector<HTMLElement>('[data-empty]');
  const active = form.querySelector<HTMLElement>('[data-active]')!;
  const activeN = form.querySelector<HTMLElement>('[data-active-n]')!;
  // Les champs cachés servent au parcours sans JS ; ici l'état vient des boutons.
  form.querySelectorAll('input[type="hidden"]').forEach((el) => el.remove());

  const state = (): FilterState => ({
    q: fold(input?.value ?? ''),
    tags: chips.filter((c) => c.dataset.filter !== 'nonvisites' && c.getAttribute('aria-pressed') === 'true').map((c) => c.dataset.filter!),
    unvisited: chips.some((c) => c.dataset.filter === 'nonvisites' && c.getAttribute('aria-pressed') === 'true'),
  });

  function apply() {
    const s = state();
    const shown = items.filter((li) => (li.hidden = !matches(li, s), !li.hidden));
    if (count) count.textContent = countLabel(shown.reduce((n, li) => n + addrsOf(li).filter((a) => addrMatches(a, s)).length, 0), shown.length) + (count.dataset.suffix ?? '');
    if (empty) empty.hidden = shown.length > 0;
    const n = s.tags.length + (s.unvisited ? 1 : 0);
    active.hidden = n === 0 && !s.q;
    activeN.textContent = n ? `${n} filtre${n > 1 ? 's' : ''} actif${n > 1 ? 's' : ''}` : 'Recherche en cours';
    const params = new URLSearchParams();
    if (input?.value.trim()) params.set('q', input.value.trim());
    for (const t of s.tags) params.append('tag', t);
    if (s.unvisited) params.set('nonvisites', '1');
    const qs = params.toString();
    history.replaceState(history.state, '', `${location.pathname}${qs ? `?${qs}` : ''}${location.hash}`);
    // « Voir sur la carte » garde les filtres (la carte ne cherche pas par texte).
    params.delete('q');
    root.querySelectorAll<HTMLAnchorElement>('[data-to-map]').forEach((a) => {
      const u = new URL(a.href); u.search = params.toString(); a.href = `${u.pathname}${u.search}`;
    });
    onChange?.(s, shown);
  }

  form.addEventListener('click', (e) => {
    const b = (e.target as HTMLElement).closest<HTMLButtonElement>('button[name="toggle"]');
    if (!b) return;
    e.preventDefault();
    if (b.value === 'tout') {
      chips.forEach((c) => c.setAttribute('aria-pressed', 'false'));
      if (input) { input.value = ''; input.dispatchEvent(new Event('input', { bubbles: true })); } // la croix du champ se cache
      apply();
      (input ?? chips[0])?.focus();
      return;
    }
    b.setAttribute('aria-pressed', String(b.getAttribute('aria-pressed') !== 'true'));
    apply();
  });
  // Bouton « Effacer les filtres » hors du formulaire (état 0 résultat).
  root.querySelectorAll<HTMLElement>('[data-clear-all]').forEach((el) => el.addEventListener('click', (e) => {
    e.preventDefault(); form.querySelector<HTMLButtonElement>('[data-clear]')!.click();
  }));
  let t: number | undefined;
  input?.addEventListener('input', () => { clearTimeout(t); t = window.setTimeout(apply, 150); });
  form.addEventListener('submit', (e) => { e.preventDefault(); clearTimeout(t); apply(); });

  // Affordance de défilement : un fondu tant qu'il reste des filtres à droite.
  const wrap = form.querySelector<HTMLElement>('[data-chips-wrap]');
  const row = form.querySelector<HTMLElement>('[data-chips]');
  if (wrap && row) {
    const more = () => wrap.toggleAttribute('data-more', row.scrollLeft + row.clientWidth < row.scrollWidth - 4);
    row.addEventListener('scroll', more, { passive: true });
    new ResizeObserver(more).observe(row);
    more();
  }
  return { apply, state };
}
