// Statuts d'ouverture d'une liste : recalculés à l'arrivée, à chaque minute, au retour dans l'app et au retour sur l'écran. Aucun appel réseau.
import { groupStatus, holidayNote, isOpen, local, opensOn, plus, statusAt, TEMP_CLOSED, TOMORROW_TAG, tomorrowLabel, type OpenStatus, type Times } from '../lib/open-status';

const DAY = 'ouvert', NOW = 'maintenant'; // OPEN_TAG et NOW_TAG de domain/cafes
const retag = (tags: string[], h: Times | null, now: Date, s: OpenStatus, day = local(now, h?.tz).day) => [...tags.filter((t) => t !== DAY && t !== NOW && t !== TOMORROW_TAG), ...(h && opensOn(h, day) ? [DAY] : []), ...(isOpen(s) ? [NOW] : []), ...(h && opensOn(h, plus(day, 1)) ? [TOMORROW_TAG] : [])];

export function keepOpenStatus(root: HTMLElement, items: HTMLElement[], gone: AbortSignal) {
  let timer = 0;
  const update = () => {
    if (!root.isConnected) return;
    // La page parle d'une ville : son jour et ses fériés, posés par Filters. Chaque café, lui, porte son fuseau avec ses horaires.
    const now = new Date(), { tz, pays } = root.querySelector<HTMLElement>('[data-filters]')?.dataset ?? {}, { day } = local(now, tz);
    const note = root.querySelector<HTMLElement>('[data-holiday]'), say = holidayNote(day, pays);
    if (note) { note.hidden = !say; note.querySelector('span')!.textContent = say; }
    let moved = false;
    // « Ouvert demain » dit son jour ; à minuit il change, et la ligne des filtres actifs avec lui.
    const chip = root.querySelector<HTMLElement>(`[data-filter="${TOMORROW_TAG}"]`), label = tomorrowLabel(day);
    if (chip && chip.dataset.label !== label) { chip.dataset.label = label; chip.querySelector('.l')!.textContent = label; moved = true; }
    for (const li of items) {
      let s: OpenStatus;
      if (li.dataset.addrs) {
        const addrs: { tags: string[]; hours: Times | null }[] = JSON.parse(li.dataset.addrs);
        const all = addrs.map((a) => (a.hours ? statusAt(a.hours, now) : TEMP_CLOSED));
        const next = JSON.stringify(addrs.map((a, i) => ({ ...a, tags: retag(a.tags, a.hours, now, all[i]) })));
        if (next !== li.dataset.addrs) { li.dataset.addrs = next; moved = true; }
        s = groupStatus(all);
      } else {
        const hours: Times | null = li.dataset.hours ? JSON.parse(li.dataset.hours) : null; // absent : fermé pour un temps
        s = hours ? statusAt(hours, now) : TEMP_CLOSED;
        const next = retag((li.dataset.tags ?? '').split(' ').filter(Boolean), hours, now, s).join(' ');
        if (next !== li.dataset.tags) { li.dataset.tags = next; moved = true; }
      }
      const el = li.querySelector<HTMLElement>('[data-open-status]');
      if (el) { el.dataset.openStatus = s.state; const t = el.querySelector('[data-open-text]')!; if (t.textContent !== s.text) t.textContent = s.text; }
    }
    if (moved) root.dispatchEvent(new Event('wc:sync')); // le filtre en cours et les compteurs suivent
    root.dispatchEvent(new Event('wc:tick')); // l'heure a pu avancer sans qu'aucun filtre ne bouge (Explorer : prochaine ouverture)
  };
  const tick = () => { update(); timer = window.setTimeout(tick, 60_050 - (Date.now() % 60_000)); };
  tick();
  root.addEventListener('wc:sync', update);
  document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'visible') update(); }, { signal: gone });
  document.addEventListener('astro:after-swap', update, { signal: gone });
  gone.addEventListener('abort', () => clearTimeout(timer));
}
