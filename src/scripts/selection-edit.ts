// Écran d'une sélection : l'aperçu et les listes suivent la saisie sans recharger la page. Le serveur calcule tout, comme sans JavaScript ;
// ici on lui renvoie le formulaire en lecture et on remplace les morceaux `data-part` de sa réponse. Rien n'est écrit.
import { mount } from './screen';

mount<HTMLFormElement>('[data-sel-form]', (form, gone) => {
  const screen = form.closest('main')!, title = form.elements.namedItem('titre') as HTMLInputElement, said = screen.querySelector('[data-dit]')!;
  const part = (root: Document | Element, name: string) => root.querySelector<HTMLElement>(`[data-part="${name}"]`);
  let ask: AbortController | undefined, wait = 0, sent = 0;

  const count = () => { const n = title.maxLength - title.value.length; form.querySelector('[data-reste]')!.textContent = `Encore ${n} caractère${n > 1 ? 's' : ''}`; };
  /** `lists` : les listes d'adresses changent aussi. Sinon on n'y touche pas : on est peut-être en train de les parcourir. */
  async function refresh(lists: boolean, by?: HTMLElement | null) {
    clearTimeout(wait);
    ask?.abort();
    ask = new AbortController();
    const q = new URLSearchParams([...new FormData(form, by)].map(([k, v]) => [k, String(v)]));
    const html = await fetch(`${form.dataset.page}?${q}`, { headers: { accept: 'text/html' }, signal: ask.signal }).then((r) => (r.ok && !r.redirected ? r.text() : null)).catch((e) => { if (e.name !== 'AbortError') said.textContent = 'Connexion perdue : l’aperçu n’est pas à jour.'; return null; });
    if (!html || !form.isConnected) return;
    const doc = new DOMParser().parseFromString(html, 'text/html'), moment = screen.querySelector<HTMLInputElement>('[name=moment]:checked')?.value;
    if (!part(doc, 'apercu')) return;
    for (const name of lists ? ['adresses', 'dates', 'creneau', 'apercu'] : ['creneau', 'apercu']) {
      const old = part(screen, name), fresh = part(doc, name);
      if (!old || !fresh) continue;
      if (name === 'apercu') for (const r of fresh.querySelectorAll<HTMLInputElement>('[name=moment]')) r.toggleAttribute('checked', r.value === moment);
      if (old.innerHTML === fresh.innerHTML && by?.getAttribute('name') !== 'creneau') continue;
      const at = old.contains(document.activeElement) ? document.activeElement as HTMLInputElement : null, id = at?.closest<HTMLElement>('[data-id]')?.dataset.id;
      old.replaceChildren(...document.importNode(fresh, true).childNodes);
      if (!at) continue;
      // Le doigt ou le clavier reste où il était : même commande, sinon une autre de la même adresse, sinon la liste où ajouter.
      const same = [...old.querySelectorAll<HTMLInputElement>(`[name="${at.name}"]:not([type=hidden], :disabled)`)];
      (same.find((x) => x.value === at.value) ?? (id ? old.querySelector<HTMLElement>(`[data-id="${id}"] button:not(:disabled)`) : null) ?? same.at(-1) ?? old.querySelector<HTMLElement>('select'))?.focus();
    }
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
    if (!(e.target as Element).matches('[data-tout]')) { clearTimeout(wait); wait = window.setTimeout(() => refresh(false), 500); }
  });
  form.addEventListener('change', (e) => { if ((e.target as Element).matches('[data-tout]')) refresh(true); });
  gone.addEventListener('abort', () => { clearTimeout(wait); ask?.abort(); });
});
