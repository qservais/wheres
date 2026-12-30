// « Comme d'hab ? » : vue un jour, touchée ou non (issue 192). Deux signaux, gardés dans un cookie de l'appareil ; hors ligne, rien ne part et rien ne casse.
// Partagé par l'Accueil et Explorer. Un envoi à la fois, dans l'ordre : chacun relit le cookie que le précédent a posé. Un par jour et par signal suffit.
let queue: Promise<unknown> = Promise.resolve();
const told: Record<string, string> = {};
export function tell(action: 'vue' | 'touche') {
  const today = new Date().toDateString();
  if (told[action] === today) return;
  told[action] = today;
  queue = queue.then(() => fetch('/api/comme-dhab/', { method: 'POST', body: new URLSearchParams({ action }), keepalive: true })).catch(() => null);
}
