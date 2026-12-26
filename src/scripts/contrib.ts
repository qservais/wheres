// Les Éclaireurs du café : la feuille des propositions et son formulaire (ContribForm.astro). Sans ce script, /contribuer/ fait tout, page par page.
// Écoutes au niveau du document, en capture : le formulaire arrive après coup, et le routeur prendrait la main sur les liens et les envois.
import { SPRITE } from '../lib/sprite';
import { shrinkPhoto } from './photo';
import { go } from './screen';

const DRAFT = 'wc:proposition', DRAFT_MS = 86_400_000;
let sheet: HTMLDialogElement | undefined, shown = '', turn = 0;
const $ = <T extends HTMLElement>(root: Pick<ParentNode, 'querySelector'>, sel: string) => root.querySelector<T>(sel);
const wide = () => matchMedia('(min-width: 48rem)').matches;

// ── Feuille ──────────────────────────────────────────────────────────────────

function dialog() {
  if (sheet) return sheet;
  sheet = document.createElement('dialog');
  sheet.className = 'ctr-sheet sheet';
  sheet.innerHTML = `<form method="dialog" class="ctr-bar"><button type="submit"><svg class="icon" width="24" height="24" aria-hidden="true"><use href="${SPRITE}#wc-close"/></svg></button></form><div class="ctr-body"></div>`;
  $(sheet, 'button')!.setAttribute('aria-label', $<HTMLElement>(document, '[data-contrib-close-label]')?.dataset.contribCloseLabel ?? 'Fermer');
  // Le retour du téléphone referme la feuille : une entrée d'historique par ouverture, reprise à la fermeture.
  sheet.addEventListener('close', () => { turn++; if (history.state?.contrib) history.back(); });
  document.body.appendChild(sheet);
  return sheet;
}
addEventListener('popstate', () => { if (sheet?.open && !history.state?.contrib) sheet.close(); });
document.addEventListener('astro:before-swap', () => { if (sheet?.open) sheet.close(); });

async function load(href: string) {
  const d = dialog(), body = $(d, '.ctr-body')!, mine = ++turn;
  d.setAttribute('aria-busy', 'true');
  const html = await fetch(href, { headers: { accept: 'text/html' } }).then((r) => (r.ok ? r.text() : null), () => null);
  if (mine !== turn) return; // feuille refermée, ou autre étape demandée entre-temps
  const fresh = html && new DOMParser().parseFromString(html, 'text/html').querySelector<HTMLElement>('[data-contrib]');
  if (!fresh) return location.assign(href); // hors ligne ou page changée : la vraie page le dira
  body.replaceChildren(document.adoptNode(fresh));
  d.removeAttribute('aria-busy');
  d.setAttribute('aria-label', fresh.dataset.title ?? '');
  d.scrollTop = 0;
  shown = href;
  ready(fresh);
  $(fresh, 'h2')?.focus({ preventScroll: true });
}

function open(href: string) {
  const d = dialog();
  if (d.open) return void load(href);
  d.classList.toggle('pop', wide());
  // Refermée puis rouverte au même endroit : ce qui était écrit est encore là.
  const same = shown === href && $(d, '[data-contrib-form]');
  if (!same) $(d, '.ctr-body')!.replaceChildren();
  d.showModal();
  history.pushState({ ...history.state, contrib: true }, '');
  if (!same) load(href);
}

document.addEventListener('click', (e) => {
  if (e.metaKey || e.ctrlKey || e.shiftKey || e.button) return;
  const a = (e.target as Element).closest?.<HTMLAnchorElement>('a[data-contrib-open], .ctr-sheet a[href]');
  if (!a || a.target) return;
  e.preventDefault();
  e.stopPropagation();
  if (a.matches('[data-contrib-open]')) {
    const url = new URL(a.href);
    // Explorer filtre sur place : le nom cherché est celui du champ, pas celui de l'arrivée sur la page.
    const typed = url.searchParams.get('type') === 'new_place' && $<HTMLInputElement>(document, '[data-explore] input[name=q]')?.value.trim();
    if (typed) url.searchParams.set('q', typed);
    return open(url.pathname + url.search);
  }
  if (a.matches('[data-contrib-step]')) return void load(a.href);
  leaveTo(a.href);
}, true);

/** Quitter la feuille vers une page : on rend d'abord l'entrée d'historique de la feuille, sinon le retour la rouvrirait. */
function leaveTo(href: string) {
  if (!sheet?.open || !history.state?.contrib) return go(href);
  addEventListener('popstate', () => setTimeout(() => go(href)), { once: true });
  sheet.close();
}

// ── Formulaire ───────────────────────────────────────────────────────────────

const visible = (el: HTMLElement) => el.getClientRects().length > 0;
const forms = new WeakSet<HTMLFormElement>();

/** Prépare un formulaire qui vient d'arriver : relecture avant l'envoi, brouillon repris, champs utiles seulement. */
function ready(root: Pick<ParentNode, 'querySelector'>) {
  const form = $<HTMLFormElement>(root, '[data-contrib-form]');
  if (!form || forms.has(form)) return;
  forms.add(form);
  $(form, '[data-nojs]')?.remove();
  restore(form);
  need(form);
  stage(form);
}
/** Un champ caché n'est jamais exigé ; un champ visible marqué data-need l'est. */
const need = (form: HTMLFormElement) => {
  form.querySelectorAll<HTMLInputElement>('[data-need]').forEach((i) => { i.required = visible(i.closest('label') ?? i); });
  form.querySelectorAll<HTMLInputElement>('[data-or]').forEach((i) => { if (!i.value.trim()) i.value = ''; i.required = !(form.elements.namedItem(i.dataset.or!) as HTMLInputElement).value.trim(); }); // l'un ou l'autre
};

const parts = (form: HTMLFormElement) => [...form.querySelectorAll<HTMLElement>('[data-part]')];
/** Étape montrée : une partie des champs (« Nouveau café » en a deux, les autres sujets une seule), ou la relecture. */
function stage(form: HTMLFormElement, step: number | 'recap' = 0) {
  const recap = step === 'recap', all = parts(form);
  if (!recap) { form.dataset.step = String(step); all.forEach((p, i) => { p.hidden = i !== step; }); }
  $(form, '[data-fields]')!.hidden = recap;
  $(form, '[data-recap-pane]')!.hidden = !recap;
  const edit = $(form, '[data-edit]')!;
  edit.hidden = !step;
  edit.textContent = recap ? edit.dataset.label! : edit.dataset.back!;
  const send = $<HTMLButtonElement>(form, '[data-send]')!;
  send.textContent = recap ? send.dataset.label! : step < all.length - 1 ? form.dataset.continueLabel! : form.dataset.nextLabel!;
  if (!recap) { $(form, '[data-match]')!.hidden = true; form.dataset.distinct = ''; }
}
const fail = (form: HTMLFormElement, text = '') => { const p = $(form, '[data-error]')!; p.textContent = text; p.hidden = !text; if (text) p.scrollIntoView({ block: 'nearest' }); };

/** « Ce que tu envoies » : chaque réponse visible, sous le nom de son champ. */
function summary(form: HTMLFormElement) {
  const rows: [string, string][] = [];
  for (const box of form.querySelectorAll<HTMLElement>('[data-recap]')) {
    if (!visible(box)) continue;
    const day = $<HTMLInputElement>(box, '[data-day]');
    if (day && !day.checked) continue;
    const parts: string[] = [];
    for (const i of box.querySelectorAll<HTMLInputElement>('input, textarea, select')) {
      if (i.matches('[data-day], [data-silent]') || !visible(i)) continue;
      if (i.type === 'radio' || i.type === 'checkbox') { if ((i as HTMLInputElement).checked) parts.push(i.nextElementSibling?.textContent?.trim() ?? ''); }
      else if (i.type === 'file') { const f = (i as HTMLInputElement).files?.[0]; if (f) parts.push(f.name); }
      else if (i.matches('select')) { // les trois listes d'une date, en une seule réponse
        const all = [...i.parentElement!.querySelectorAll('select')];
        if (all[0].name === i.name && i.value) parts.push(all.map((x) => x.selectedOptions[0].text).join(' '));
      }
      else if (i.value.trim()) { if (i.matches('[data-time]') && /-c\d$/.test(i.name) && parts.length) parts[parts.length - 1] += `–${i.value}`; else parts.push(i.value.trim()); }
    }
    if (parts.length) rows.push([box.dataset.recap!, parts.join(', ')]);
  }
  $(form, '[data-recap-pane] dl')!.replaceChildren(...rows.map(([k, v]) => {
    const row = document.createElement('div'), dt = document.createElement('dt'), dd = document.createElement('dd');
    dt.textContent = k; dd.textContent = v; row.replaceChildren(dt, dd);
    return row;
  }));
}

/** Texte et choix d'un invité, gardés sur l'appareil le temps de se connecter. Jamais la photo. */
function keep(form: HTMLFormElement) {
  const data = [...new FormData(form)].filter(([k, v]) => typeof v === 'string' && !['cle', 'type', 'lang', 'cafeId'].includes(k));
  try { localStorage.setItem(DRAFT, JSON.stringify({ at: Date.now(), key: form.dataset.key, data })); } catch { /* stockage indisponible : le texte sera à refaire */ }
}
function restore(form: HTMLFormElement) {
  try {
    const d = JSON.parse(localStorage.getItem(DRAFT) ?? 'null') as { at: number; key: string; data: [string, string][] } | null;
    if (!d) return;
    if (Date.now() - d.at > DRAFT_MS) return localStorage.removeItem(DRAFT);
    if (d.key !== form.dataset.key) return;
    form.querySelectorAll<HTMLInputElement>('input[type=checkbox], input[type=radio]').forEach((i) => { i.checked = d.data.some(([k, v]) => k === i.name && v === i.value); });
    for (const [k, v] of d.data) for (const i of form.querySelectorAll<HTMLInputElement>(`[name="${CSS.escape(k)}"]:not([type=checkbox], [type=radio], [type=file])`)) i.value = v;
  } catch { /* brouillon illisible : formulaire vide */ }
}

// Nom du fichier choisi : le texte du navigateur (« No file chosen ») parle la langue de l'appareil, pas celle de la page.
document.addEventListener('change', (e) => {
  const i = e.target as HTMLInputElement;
  if (i.type === 'file' && i.closest('[data-contrib-form]')) i.closest('.ctr-file')!.querySelector('[data-file]')!.textContent = i.files?.[0]?.name ?? '';
});
document.addEventListener('change', (e) => { const f = (e.target as Element).closest?.<HTMLFormElement>('[data-contrib-form]'); if (f) need(f); });
document.addEventListener('click', (e) => {
  const form = (e.target as Element).closest?.('[data-edit]')?.closest<HTMLFormElement>('[data-contrib-form]');
  if (form) { stage(form); fail(form); $(form, '[data-fields] :is(input, select, textarea)')?.focus(); }
});

document.addEventListener('submit', async (e) => {
  const form = e.target as HTMLFormElement;
  if (form.matches('[data-contrib-question]')) return question(e as SubmitEvent, form);
  if (!form.matches('[data-contrib-form]')) return;
  e.preventDefault();
  e.stopPropagation();
  fail(form);
  const recap = $(form, '[data-recap-pane]')!;
  if (recap.hidden) {
    need(form);
    if (!form.reportValidity()) return;
    const all = parts(form), next = Number(form.dataset.step) + 1;
    if (next < all.length) {
      stage(form, next);
      all[next].focus({ preventScroll: true });
    } else {
      all.forEach((p) => { p.hidden = false; }); // la relecture reprend toutes les étapes
      summary(form);
      stage(form, 'recap');
      $(recap, 'h3')!.focus({ preventScroll: true });
    }
    if (sheet?.contains(form)) sheet.scrollTop = 0; else form.scrollIntoView({ block: 'start' });
    return;
  }
  const login = $<HTMLAnchorElement>(form, '[data-login]');
  if (login) { keep(form); return leaveTo(login.href); }

  const send = $<HTMLButtonElement>(form, '[data-send]')!;
  if (send.disabled) return;
  const label = send.textContent;
  send.disabled = true;
  send.textContent = form.dataset.sending!;
  form.setAttribute('aria-busy', 'true');
  const body = new FormData(form), photo = body.get('photo');
  if (form.dataset.distinct) body.set('autre', 'oui');
  const small = photo instanceof File && photo.size ? await shrinkPhoto(photo) : null;
  if (small) body.set('photo', small, 'photo.jpg');
  const res = await fetch(form.action, { method: 'POST', body, headers: { accept: 'application/json' } }).catch(() => null);
  const out = res?.headers.get('content-type')?.includes('json') ? (await res.json().catch(() => null)) as { message?: string; matches?: { name: string; address: string; href: string }[] } | null : null;
  form.removeAttribute('aria-busy');
  send.disabled = false;
  send.textContent = label;
  if (res?.ok) {
    try { localStorage.removeItem(DRAFT); } catch { /* rien à effacer */ }
    document.dispatchEvent(new CustomEvent('wc:haptic', { detail: 'tab' })); // l'app y répond (native.ts)
    const host = form.closest<HTMLElement>('[data-contrib]')!;
    const lang = String(body.get('lang'));
    const html = await fetch(`/${lang}/contribuer/?envoi=ok`).then((r) => (r.ok ? r.text() : null), () => null);
    const done = html && new DOMParser().parseFromString(html, 'text/html').querySelector<HTMLElement>('[data-contrib]');
    if (!done) return location.assign(`/${lang}/profil/contributions/`); // envoyée : le suivi la montre
    shown = '';
    host.replaceWith(document.adoptNode(done));
    $(done, 'h2')?.focus({ preventScroll: true });
    if (sheet?.contains(done)) sheet.scrollTop = 0; else scrollTo({ top: 0 });
    return;
  }
  if (res?.status === 409 && out?.matches?.length) {
    const box = $(form, '[data-match]')!;
    $(box, 'ul')!.replaceChildren(...out.matches.map((m) => {
      const li = document.createElement('li'), a = document.createElement('a'), b = document.createElement('strong'), s = document.createElement('span');
      a.href = m.href; b.textContent = m.name; s.textContent = ` ${m.address}`; a.replaceChildren(b, s); li.appendChild(a);
      return li;
    }));
    box.hidden = false;
    form.dataset.distinct = '1'; // le bouton dit maintenant « C'est une autre adresse »
    send.textContent = send.dataset.other!;
    $(box, 'h3')!.focus();
    return;
  }
  if (out?.message) { stage(form); need(form); return fail(form, out.message); } // une réponse à corriger : retour aux champs, rien n'est perdu
  fail(form, form.dataset.failed);
}, true);

// ── Question du ticket ───────────────────────────────────────────────────────

async function question(e: SubmitEvent, form: HTMLFormElement) {
  e.preventDefault();
  e.stopPropagation();
  const answer = (e.submitter as HTMLButtonElement).value, said = $(form, '[data-said]')!;
  const res = await fetch(form.action, { method: 'POST', body: new FormData(form, e.submitter), headers: { accept: 'application/json' } }).catch(() => null);
  if (!res?.ok) { said.textContent = form.dataset.failed!; return; }
  if (answer === 'skip') return form.remove();
  form.querySelectorAll('p:not([data-said]), .vq-row').forEach((x) => x.remove());
  said.textContent = form.dataset.thanks!;
  if (answer === 'no' && form.dataset.fix) open(form.dataset.fix);
}

ready(document);
document.addEventListener('astro:page-load', () => ready(document));
document.addEventListener('astro:after-swap', () => ready(document));
