// Écran d'une sélection : l'aperçu et les listes suivent la saisie sans recharger la page. Le serveur calcule tout, comme sans JavaScript ;
// ici on lui renvoie le formulaire en lecture et on remplace les morceaux `data-part` de sa réponse. Rien n'est écrit.
import { mount } from './screen';

mount<HTMLFormElement>('[data-sel-form]', (form, gone) => {
  const screen = form.closest('main')!, title = form.elements.namedItem('titre') as HTMLInputElement, said = screen.querySelector('[data-dit]')!;
  const part = (root: Document | Element, name: string) => root.querySelector<HTMLElement>(`[data-part="${name}"]`);
  let ask: AbortController | undefined, wait = 0, sent = 0;

  /** Les rubriques visibles de l'aperçu réduit : où elles sont dans leur feuille, et ce qu'elles montrent. */
  type Vue = Map<string, { el: HTMLElement; top: number; html: string }>;
  const vue = (): Vue => new Map([...screen.querySelectorAll<HTMLElement>('[data-rub]')].filter((el) => el.offsetParent).map((el) => [el.dataset.rub!, { el, top: el.offsetTop, html: el.innerHTML }]));
  let posee = vue();
  /** Une rubrique qui change de place y glisse, comme un papier qu'on déplace. `neuf` : un autre lecteur ou un autre moment, ce qui a changé se déroule. */
  function poser(neuf = false) {
    const avant = posee;
    posee = vue();
    if (matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    for (const [k, { el, top, html }] of posee) {
      const old = avant.get(k), d = old ? old.top - top : 0, o = { duration: 460, easing: 'cubic-bezier(0.22, 1, 0.36, 1)' };
      // Celle qui monte passe par-dessus celle qui descend.
      if (Math.abs(d) > 1) el.animate({ translate: [`0 ${d}px`, '0 0'], rotate: ['0deg', d > 24 ? '-1.6deg' : '0deg', '0deg'], zIndex: d > 0 ? [2, 2] : [1, 1] }, o);
      if (neuf && avant.size && old?.html !== html) el.animate({ clipPath: ['inset(100% 0 0 0)', 'inset(0)'] }, { ...o, duration: 320 });
    }
  }

  const count = () => { const n = title.maxLength - title.value.length; form.querySelector('[data-reste]')!.textContent = `Encore ${n} caractère${n > 1 ? 's' : ''}`; };
  /** `lists` : les listes d'adresses changent aussi. Sinon on n'y touche pas : on est peut-être en train de les parcourir. */
  async function refresh(lists: boolean, by?: HTMLElement | null, place = false) {
    clearTimeout(wait);
    ask?.abort();
    ask = new AbortController();
    const q = new URLSearchParams([...new FormData(form, by)].map(([k, v]) => [k, String(v)]));
    const html = await fetch(`${form.dataset.page}?${q}`, { headers: { accept: 'text/html' }, signal: ask.signal }).then((r) => (r.ok && !r.redirected ? r.text() : null)).catch((e) => { if (e.name !== 'AbortError') said.textContent = 'Connexion perdue : l’aperçu n’est pas à jour.'; return null; });
    if (!html || !form.isConnected) return;
    const doc = new DOMParser().parseFromString(html, 'text/html'), vus = [...screen.querySelectorAll<HTMLInputElement>(':is([name=moment], [name=lecteur]):checked')].map((r) => r.value);
    if (!part(doc, 'apercu')) return;
    posee = vue();
    for (const name of lists ? ['adresses', 'dates', 'creneau', 'apercu'] : ['creneau', 'apercu']) {
      const old = part(screen, name), fresh = part(doc, name);
      if (!old || !fresh) continue;
      if (name === 'apercu') for (const r of fresh.querySelectorAll<HTMLInputElement>('[name=moment], [name=lecteur]')) r.toggleAttribute('checked', vus.includes(r.value));
      if (old.innerHTML === fresh.innerHTML && by?.getAttribute('name') !== 'creneau') continue;
      const at = old.contains(document.activeElement) ? document.activeElement as HTMLInputElement : null, id = at?.closest<HTMLElement>('[data-id]')?.dataset.id;
      old.replaceChildren(...document.importNode(fresh, true).childNodes);
      if (!at) continue;
      // Le doigt ou le clavier reste où il était : même commande, sinon une autre de la même adresse, sinon la liste où ajouter.
      const same = [...old.querySelectorAll<HTMLInputElement>(`[name="${at.name}"]:not([type=hidden], :disabled)`)];
      (same.find((x) => x.value === at.value) ?? (id ? old.querySelector<HTMLElement>(`[data-id="${id}"] button:not(:disabled)`) : null) ?? same.at(-1) ?? old.querySelector<HTMLElement>('select'))?.focus();
    }
    poser();
    if (place) said.textContent = screen.querySelector(`[data-moment=pendant] .place[data-lecteur="${screen.querySelector<HTMLInputElement>('[name=lecteur]:checked')?.value}"]`)?.textContent ?? '';
    const t = doc.getElementById('titre') as HTMLInputElement;
    Object.assign(title, { placeholder: t.placeholder, required: t.required });
    const li = by?.getAttribute('name') && [...form.querySelectorAll<HTMLElement>('.sel-list li')].find((x) => x.dataset.id === (by as HTMLButtonElement).value);
    if (li) said.textContent = `${li.querySelector('strong')!.textContent}, position ${[...li.parentElement!.children].indexOf(li) + 1}`;
  }

  count();
  form.addEventListener('submit', (e) => {
    const by = e.submitter as HTMLButtonElement | null;
    if (by?.formMethod !== 'get') {
      if (Date.now() - sent < 4000) { e.preventDefault(); e.stopPropagation(); } // deux appuis de suite feraient deux brouillons
      else sent = Date.now();
      return;
    }
    e.preventDefault(); // avant le routeur : la page ne change pas
    refresh(true, by);
  });
  form.addEventListener('input', (e) => {
    if (e.target === title) count();
    if ((e.target as HTMLInputElement).name === 'avant') return void refresh(false, null, true);
    if (!(e.target as Element).matches('[data-tout]')) { clearTimeout(wait); wait = window.setTimeout(() => refresh(false), 500); }
  });
  form.addEventListener('change', (e) => { if ((e.target as Element).matches('[data-tout]')) refresh(true); });
  // Autre moment, autre lecteur : tout est déjà dans la page. On mesure avant l'appui, on glisse après.
  for (const t of ['pointerdown', 'keydown']) screen.addEventListener(t, () => { posee = vue(); }, { capture: true, signal: gone });
  screen.addEventListener('change', (e) => { if ((e.target as Element).matches('[name=moment], [name=lecteur]')) poser(true); }, { signal: gone });
  gone.addEventListener('abort', () => { clearTimeout(wait); ask?.abort(); });
});
