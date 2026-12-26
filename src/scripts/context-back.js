// Retour contextuel de la fiche café : libellé de la vraie provenance, déduit d'un référent interne (même origine, route connue).
// Pas de provenance sûre → null : le lien garde sa cible canonique (page ville) et le navigateur fait le reste.
// JS simple (pas de TS) : ContextBack l'insère tel quel en script classique, juste après le lien, pour que le bon libellé
// soit là dès la première image (pas de « Liège » qui devient « Explorer »). Les `export` sont retirés à l'insertion.

/** @type {[RegExp, string][]} Rubriques connues → libellé du bouton retour. */
export const BACK_ROUTES = [
  [/^\/[a-z]{2}\/explore\/$/, 'Explorer'],
  [/^\/[a-z]{2}\/carte\/$/, 'Carte'],
  [/^\/[a-z]{2}\/passport\/$/, 'Passeport'],
  [/^\/[a-z]{2}\/favorites\/$/, 'À visiter'],
  [/^\/[a-z]{2}\/classement\/$/, 'Classement'],
  [/^\/[a-z]{2}\/profil\/$/, 'Profil'],
  [/^\/[a-z]{2}\/$/, 'Accueil'],
  [/^\/[a-z]{2}\/passport\/journal\/$/, 'Journal'],
  [/^\/[a-z]{2}\/passport\/planche\/$/, 'Ma planche'],
  [/^\/[a-z]{2}\/profil\/parametres\/$/, 'Paramètres'],
  [/^\/[a-z]{2}\/[a-z-]+\/[a-z0-9-]+\/quartier\/[a-z0-9-]+\/$/, 'Quartier'], // tour de quartier : on y revient là où on l'a quitté
  [/^\/[a-z]{2}\/[a-z-]+\/[a-z0-9-]+\/[a-z0-9-]+\/$/, 'Café'], // fiche café (/fr/pays/ville/slug/)
];

/**
 * Libellé du retour si le référent est une page interne connue, sinon null.
 * Un référent égal à la fiche elle-même (rechargement, retour de formulaire) n'est pas une provenance : pas de boucle.
 * @param {string} referrer @param {string} here @param {{ path: string, name: string }} city
 * @returns {string | null}
 */
export function backLabel(referrer, here, city) {
  let from, now;
  try { from = new URL(referrer); now = new URL(here); } catch { return null; }
  if (from.origin !== now.origin || from.pathname === now.pathname) return null;
  const p = from.pathname;
  if (p === city.path) return city.name;
  // Autre fiche de la même ville (« Autour de ce café », « Dans le même esprit »).
  const hit = BACK_ROUTES.find(([re]) => re.test(p));
  // Sous-page voisine connue (journal → planche) : son propre libellé, pas « Café précédent ».
  if (p.startsWith(city.path) && /^[a-z0-9-]+\/$/.test(p.slice(city.path.length))) return hit && hit[1] !== 'Café' ? hit[1] : 'Café précédent';
  return hit ? hit[1] : null;
}

/** Provenance : `from`, posé par le routeur (src/scripts/router.ts), ou le référent à l'ouverture du site. Branche le lien [data-context-back] : libellé réel et history.back() si l'onglet peut revenir en arrière. */
export function initContextBack(/** @type {HTMLAnchorElement | null} */ a) {
  if (!a) return;
  const label = backLabel(history.state?.from ?? document.referrer, location.href, { path: a.dataset.cityPath || '', name: a.dataset.cityName || '' });
  const nav = /** @type {any} */ (window).navigation;
  const canGoBack = typeof nav?.canGoBack === 'boolean' ? nav.canGoBack : history.length > 1; // onglet neuf (clic molette) : non
  // La fiche gardée en mémoire repasse ici à chaque ouverture : tout est réécrit, et `onclick` plutôt qu'un écouteur de plus.
  const back = label && canGoBack ? label : null;
  a.querySelector('[data-label]').textContent = back ?? a.dataset.cityName;
  a.setAttribute('aria-label', `Retour : ${back ?? a.dataset.cityName}`);
  a.onclick = null;
  if (!back) return;
  // Retour natif : l'écran quitté revient tel quel, filtres, défilement et carte (router.ts) ; le lien canonique reste pour le clic molette.
  a.onclick = (e) => {
    if (e.metaKey || e.ctrlKey || e.shiftKey || e.altKey || e.button !== 0) return;
    e.preventDefault();
    history.back();
  };
}
