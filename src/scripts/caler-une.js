// La une au repos, au téléphone : chaque commande est entière au-dessus de la barre, ou entière dessous (issue 219).
// La photo cède d'abord de sa hauteur (`--retrait`) pour remonter la dernière ligne de la une ; si la place manque, elle s'ajuste de quelques
// points et la ligne passe d'un bloc sous la barre. `.seuil` marque le haut de la barre et de son tampon : aucune mesure n'est recopiée ici.
// Écrite dans la page avant sa première image (index.astro, ?raw) et rappelée par scripts/accueil.ts : rien d'importé, rien de typé.
// `ac` : l'Accueil à mesurer. Pendant un changement d'écran, l'ancien et le nouveau sont ensemble dans le document.
export function calerUne(ac) {
  const seuil = ac && ac.querySelector('.seuil');
  if (!seuil) return;
  ac.style.removeProperty('--retrait');
  const une = [...ac.querySelectorAll('[data-une]')].find((x) => !x.hidden), photo = une && une.querySelector('[data-cede]'), suite = photo || (une && une.querySelector('[data-pousse]'));
  if (!suite || !seuil.getClientRects().length) return; // ordinateur : pas de barre, `.seuil` n'est pas affiché
  // Un écran qui arrive en glissant est mesuré à sa place d'arrivée, pas en route ; `bottom`, parce qu'un parent qui glisse emporte aussi ses éléments fixes.
  let place = 0;
  for (let x = ac; x; x = x.offsetParent) place += x.offsetTop;
  const bas = innerHeight - parseFloat(getComputedStyle(seuil).bottom), y = place - ac.getBoundingClientRect().top, h = suite.getBoundingClientRect(), sous = photo ? h.bottom - 8 : h.top;
  // Le texte d'un lien compte, pas l'air autour de sa cible ; un bouton plein compte en entier.
  const lignes = [...ac.querySelectorAll('a, button')].flatMap((x) => {
    const r = x.getBoundingClientRect();
    if (!r.width || x.closest('[inert]') || r.top < sous || r.height > 120) return [];
    const m = (r.top + r.bottom) / 2 + y, d = x.classList.contains('act') ? r.height / 2 : Math.min(r.height / 2, 16);
    return [{ haut: m - d, bas: m + d, une: une.contains(x) && !x.closest('.masquer') }];
  });
  const coupe = (n) => lignes.some((l) => l.haut - n < bas + 8 && l.bas - n > bas), fin = Math.max(0, ...lignes.filter((l) => l.une).map((l) => l.bas));
  const max = photo ? Math.round(h.height * 0.3) : 14, entiere = Math.max(0, Math.ceil(fin - bas)), suiteDe = (a, b) => Array.from({ length: Math.max(0, b - a + 1) }, (_, i) => a + i);
  const n = [...suiteDe(entiere, max), ...suiteDe(0, max), ...suiteDe(1, 72).map((i) => -i)].find((i) => !coupe(i)) || 0;
  if (n) ac.style.setProperty('--retrait', n + 'px');
}
