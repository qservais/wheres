// Statuts d'ouverture d'une liste : recalculés à l'arrivée, à chaque minute, au retour dans l'app et au retour sur l'écran. Aucun appel réseau.
import { groupStatus, isOpen, statusAt, TEMP_CLOSED, type OpenStatus, type Times } from '../lib/open-status';

const NOW = 'maintenant';
const retag = (tags: string[], on: boolean) => [...tags.filter((t) => t !== NOW), ...(on ? [NOW] : [])];

export function keepOpenStatus(root: HTMLElement, items: HTMLElement[], gone: AbortSignal) {
  let timer = 0;
  const update = () => {
    if (!root.isConnected) return;
    const now = new Date();
    let moved = false;
    for (const li of items) {
      let s: OpenStatus;
      if (li.dataset.addrs) {
        const addrs: { tags: string[]; hours: Times | null }[] = JSON.parse(li.dataset.addrs);
        const all = addrs.map((a) => (a.hours ? statusAt(a.hours, now) : TEMP_CLOSED));
        const next = JSON.stringify(addrs.map((a, i) => ({ ...a, tags: retag(a.tags, isOpen(all[i])) })));
        if (next !== li.dataset.addrs) { li.dataset.addrs = next; moved = true; }
        s = groupStatus(all);
      } else {
        if (!li.dataset.hours) continue; // fermé pour un temps : rien à recalculer
        s = statusAt(JSON.parse(li.dataset.hours), now);
        const next = retag((li.dataset.tags ?? '').split(' ').filter(Boolean), isOpen(s)).join(' ');
        if (next !== li.dataset.tags) { li.dataset.tags = next; moved = true; }
      }
      const el = li.querySelector<HTMLElement>('[data-open-status]');
      if (el) { el.dataset.openStatus = s.state; const t = el.querySelector('[data-open-text]')!; if (t.textContent !== s.text) t.textContent = s.text; }
    }
    if (moved) root.dispatchEvent(new Event('wc:sync')); // le filtre en cours et les compteurs suivent
  };
  const tick = () => { update(); timer = window.setTimeout(tick, 60_050 - (Date.now() % 60_000)); };
  tick();
  root.addEventListener('wc:sync', update);
  document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'visible') update(); }, { signal: gone });
  document.addEventListener('astro:after-swap', update, { signal: gone });
  gone.addEventListener('abort', () => clearTimeout(timer));
}
