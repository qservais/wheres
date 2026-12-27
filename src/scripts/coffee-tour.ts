// Coffee Tour lancé sur l'iPhone (TourPlugin.swift) : une activité en direct, de « Commencer » à la fin du tour.
// La session vit sur l'appareil, liée au compte. La progression vient toujours du serveur ; le prochain café se choisit côté iPhone, avec les horaires.
import type { Plugin } from './native';
import { tourClosed, tourWarning, type Times } from '../lib/open-status';
import { track } from './analytics';
import { mount } from './screen';

const KEY = 'wc:app:tour';
const LIFE = 8 * 36e5; // iOS arrête de lui-même une activité en direct au bout de 8 heures
const PAUSE = 6e4; // d'un écran à l'autre, une relecture par minute suffit ; une visite acceptée passe toujours
interface Tour { me: string; path: string; ids: string[]; at: number; done?: number } // done : cafés déjà au passeport, à la dernière lecture

export function bindTour(tour: Plugin, whoami: () => string) {
  let busy = false, again = false, last = 0;
  const current = (): Tour | null => JSON.parse(localStorage.getItem(KEY) ?? 'null');
  const store = (t: Tour | null) => {
    if (t) localStorage.setItem(KEY, JSON.stringify(t)); else localStorage.removeItem(KEY);
    document.dispatchEvent(new Event('wc:tour'));
  };
  const stop = async () => { store(null); try { await tour.end(); } catch { /* déjà finie */ } };
  /** Les cafés du tour déjà dans mon passeport. Échoue hors ligne, ou si le serveur ne me reconnaît plus : on ne montre pas « 0 café » à tort. */
  const seenOf = async (ids: string[]): Promise<string[]> => {
    const res = await fetch('/api/proximite.json');
    const { cafes } = await res.json() as { cafes: Record<string, { seen?: boolean }> };
    if (!ids.some((id) => id in cafes)) throw new Error('Passeport illisible');
    return ids.filter((id) => cafes[id]?.seen);
  };

  const refresh = async (force = false) => {
    const t = current();
    if (!t) return;
    if (t.me !== whoami() || Date.now() - t.at >= LIFE) return stop();
    if (busy) { again ||= force; return; }
    if (!force && Date.now() - last < PAUSE) return;
    busy = true;
    last = Date.now();
    try {
      const seen = await seenOf(t.ids);
      if (current()?.at === t.at) { // sinon : arrêté ou remplacé pendant la lecture
        store(seen.length === t.ids.length ? null : { ...t, done: seen.length }); // l'iPhone montre « Tour terminé », puis retire l'activité
        await tour.update({ ids: t.ids, seen, until: t.at + LIFE });
      }
    } catch { last = 0; /* hors ligne : l'activité garde son dernier état, on réessaie à l'écran suivant */ }
    busy = false;
    if (again) { again = false; await refresh(true); }
  };

  if (!current()) tour.end().catch(() => {}); // une activité sans session (stockage effacé, app tuée au mauvais moment) ne reste pas
  mount('main', () => { refresh(); });
  document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'visible') refresh(); });
  document.addEventListener('wc:visit', () => { refresh(true); });

  // Pastille « Tour en cours » (Base.astro) : sur tous les écrans sauf la page du tour, qui a déjà son bouton « Arrêter ».
  mount<HTMLAnchorElement>('[data-tour-live]', (pill) => {
    const text = pill.querySelector('span')!;
    const show = () => {
      const t = current(), on = !!t && t.me === whoami() && t.path !== location.pathname;
      if (on) { // éteinte, elle garde son texte le temps de sortir
        pill.href = `${t.path}#list-title`;
        text.textContent = `Tour en cours${t.done === undefined ? '' : ` · ${t.done}/${t.ids.length}`}`;
      }
      pill.toggleAttribute('data-on', on);
    };
    for (const e of ['wc:tour', 'astro:after-swap']) document.addEventListener(e, show);
    show();
  });

  mount('[data-coffee-tour]', (box, gone) => {
    const btn = box.querySelector('button')!, msg = box.querySelector('p')!, pop = box.querySelector('dialog');
    const { path = '', label = '', ids = '' } = box.dataset;
    let warned = false; // des adresses qui restent sont fermées pour aujourd'hui : on le dit une fois, le clic suivant part quand même
    const show = () => {
      const on = current()?.path === path;
      btn.textContent = on ? 'Arrêter' : warned ? 'Commencer quand même' : 'Commencer';
      box.toggleAttribute('data-warned', warned && !on); // le bouton prend sa ligne (ThemePage.astro)
    };
    const calm = () => { if (warned) { warned = false; msg.textContent = ''; } show(); };
    // Les horaires et « Dans ton passeport » sont ceux des cartes du tour (ThemePage.astro), dans l'ordre : aucun appel de plus.
    const closed = () => tourWarning(tourClosed([...(box.closest('main') ?? document).querySelectorAll<HTMLElement>('[data-open-list] > li')]
      .map((li) => ({ seen: !!li.querySelector('.seen'), times: li.dataset.hours ? JSON.parse(li.dataset.hours) as Times : null })), new Date()));
    btn.addEventListener('click', async () => {
      const warn = current()?.path === path || warned ? '' : closed();
      if (warn) { warned = true; msg.textContent = warn; return show(); }
      btn.disabled = true;
      msg.textContent = '';
      if (current()?.path === path) await stop();
      else try {
        const t: Tour = { me: whoami(), path, ids: ids.split(' '), at: Date.now() };
        const seen = await seenOf(t.ids);
        const { on } = await tour.start({ label, path, ids: t.ids, seen, until: t.at + LIFE });
        // Départ réussi : une carte au centre de l'écran (ThemePage.astro), une ligne sous le bouton passait inaperçue. Un échec reste dit sous le bouton.
        if (on) { store({ ...t, done: seen.length }); track('tour_start', { item: label }); if (pop?.isConnected) pop.showModal(); } // écran quitté entre-temps : le tour est lancé, sans carte
        else msg.textContent = 'Impossible de l’afficher : autorise les activités en direct dans Réglages, Where’s Coffee?, puis réessaie.';
      } catch { msg.textContent = 'Le tour n’a pas pu commencer. Vérifie ta connexion, puis réessaie.'; }
      btn.disabled = false;
    });
    document.addEventListener('wc:tour', calm, { signal: gone }); // le tour se finit aussi depuis un autre écran
    document.addEventListener('astro:after-swap', calm, { signal: gone }); // écran quitté : l'avertissement ne l'attend pas au retour
    show();
    box.hidden = false;
  });
}
