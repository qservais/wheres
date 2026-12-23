// En-têtes entre le routeur du navigateur (src/scripts/router.ts) et le serveur.
/** Écran lu d'avance, peut-être jamais ouvert : le serveur n'attribue ni n'annonce rien. */
export const AHEAD = 'x-wc-ahead';
/** Écran réellement ouvert, sans changement de document : il compte comme une page vue (jour d'activité). */
export const NAV = 'x-wc-nav';
/** Réponse : cet écran a quelque chose à annoncer une seule fois, il ne se garde pas d'avance. */
export const LIVE = 'x-wc-live';
