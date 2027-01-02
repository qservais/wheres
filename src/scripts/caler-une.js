// La une au repos, au téléphone : rien d'elle, ni nom, ni horaire, ni bouton, n'est coupé par la barre ou ne dépasse dessous (issue 219).
// Deux réglages : la photo cède de sa hauteur (`--retrait`, au plus la part écrite dans `data-cede`) et ce qui ne tient pas passe d'un bloc sous l'écran
// (marge en plus sur un `data-pousse`). Le calage retenu coûte le moins : photo entière, bouton principal visible, peu de blanc (une photo plus haute vaut mieux qu'un trou).
// `.seuil` marque le haut de la barre et de son tampon : aucune mesure n'est recopiée ici. `data-court` : écran court, titres et marges serrés (accueil.css).
// Écrite dans la page avant sa première image (index.astro, ?raw) et rappelée par scripts/accueil.ts : rien d'importé, rien de typé.
// `ac` : l'Accueil à mesurer. Pendant un changement d'écran, l'ancien et le nouveau sont ensemble dans le document.
// `tenir` : la page est déjà sous les yeux (le bandeau « Hors ligne » vient de la pousser). La photo ne grandit pas, elle ne peut que céder.
export function calerUne(ac, tenir) {
  const seuil = ac && ac.querySelector('.seuil');
  if (!seuil) return;
  // Une photo qui se pose est mesurée à sa place d'arrivée, pas en route : ses mouvements sont mis à leur fin le temps de la mesure, puis reprennent où ils en étaient.
  const enRoute = (ac.getAnimations ? ac.getAnimations({ subtree: true }) : []).filter((a) => a.playState === 'running' && a.timeline === document.timeline && a.effect.getComputedTiming().endTime < Infinity).map((a) => [a, a.currentTime]);
  for (const [a] of enRoute) a.currentTime = a.effect.getComputedTiming().endTime;
  mesurer(ac, tenir, seuil);
  for (const [a, t] of enRoute) a.currentTime = t;
}
function mesurer(ac, tenir, seuil) {
  const ecran = innerHeight + 8, une = [...ac.querySelectorAll('[data-une]')].find((x) => !x.hidden), page = ac.querySelector('.suite');
  const avant = (tenir && parseFloat(ac.style.getPropertyValue('--retrait'))) || 0;
  ac.style.removeProperty('--retrait');
  for (const x of ac.querySelectorAll('[data-pousse]')) x.style.removeProperty('margin-top');
  ac.dataset.court = innerHeight < 600 ? 'tres' : innerHeight < 700 ? 'oui' : 'non';
  // `ecran` a 8 px de plus que l'écran : les lettres d'un titre dépassent un peu de sa ligne.
  if (!une || !seuil.getClientRects().length) return; // ordinateur : pas de barre, `.seuil` n'est pas affiché
  // Un écran qui arrive en glissant est mesuré à sa place d'arrivée, pas en route ; `bottom`, parce qu'un parent qui glisse emporte aussi ses éléments fixes.
  let place = 0;
  for (let x = ac; x; x = x.offsetParent) place += x.offsetTop;
  const bas = innerHeight - parseFloat(getComputedStyle(seuil).bottom), y = place - ac.getBoundingClientRect().top;
  const photo = une.querySelector('[data-cede]'), h = photo && photo.getBoundingClientRect();
  // Les trois envies partagent la même place : c'est la plus longue qui compte, et rien ne saute quand on change d'idée.
  // Les lignes d'un bloc : le texte d'un lien compte, pas l'air autour de sa cible ; un bouton plein compte en entier. Plus haut que 130 px, c'est une photo, sauf une adresse au long nom.
  const lignes = (bloc, depuis) => [...bloc.querySelectorAll('a, button, h2, p')].flatMap((x) => {
    const r = x.getBoundingClientRect(), plein = x.matches('.act, .ligne, h2, p');
    if (!r.width || r.top < depuis || (r.height > 130 && !x.matches('.ligne')) || (x.closest('[inert]') && !x.closest('.id-infos')) || !x.textContent.trim()) return [];
    const m = (r.top + r.bottom) / 2 + y, d = plein ? r.height / 2 : Math.min(r.height / 2, 16);
    return [{ x, haut: m - d, bas: m + d, cle: x.matches('.act-main') }];
  });
  // Un groupe par bloc qu'on peut pousser : ce qui le précède ne bouge pas, ce qui le suit descend avec lui.
  const crans = [...une.querySelectorAll('[data-pousse]')], groupes = [null, ...crans].map((x) => ({ x, l: [] }));
  for (const l of lignes(une, h ? h.bottom - 8 : 0)) groupes[crans.filter((c) => c.contains(l.x) || c.compareDocumentPosition(l.x) & 4).length].l.push(l);
  const essai = (n) => {
    let cout = (n < 0 ? -n * 0.4 : n) + (h && h.bottom - n + y > bas ? 300 : 0), descente = 0, fin = 0; // la photo porte le nom : elle tient toute au-dessus
    const pousses = groupes.map(({ x, l }) => {
      const dans = (p) => l.reduce((c, k) => c + (k.bas - n + descente + p > bas && k.haut - n + descente + p < ecran ? 200 : 0) + (k.cle && k.bas - n + descente + p > bas ? 90 : 0), 0);
      let p = 0, c = dans(0);
      if (x && c) for (let q = 4; q < 150; q += 4) { const d = dans(q) + Math.max(0, bas - fin, q - 40); if (d < c) { c = d; p = q; } }
      // Les deux autres envies valent qu'on rogne la photo : sans elles au premier écran, rien ne dit qu'on peut changer d'idée.
      if (x && x.matches('.id-gestes') && l.length && l[0].haut - n + descente + p >= bas) c += 130;
      cout += c; descente += p;
      for (const k of l) if (k.bas - n + descente <= bas) fin = Math.max(fin, k.bas - n + descente);
      return p;
    });
    return { n, cout, pousses };
  };
  // Une photo ne devient pas une frise : `data-plancher`, sa largeur sur sa hauteur au plus (un peu plus sur un écran très court ou en très grand texte). Un timbre (`data-fixe`) ne grandit pas : il sortirait de l'écran.
  const enorme = parseFloat(getComputedStyle(document.documentElement).fontSize) >= 24, mieux = [0, avant], cede = h ? Math.min(h.height * photo.dataset.cede, photo.dataset.plancher ? h.height - photo.offsetWidth / (innerHeight < 600 || enorme ? 2.2 : photo.dataset.plancher) : Infinity) : 0;
  const part = enorme && une.dataset.une !== 'dhab' ? 0.4 : 1; // très grand texte : la page défile, l'illustration reste lisible ; « Comme d'hab ? », lui, garde son bouton au premier écran, même hors ligne
  if (h) for (let i = 2; i <= cede * part; i += 2) mieux.push(i);
  if (h && !('fixe' in photo.dataset)) for (let i = 2; i <= 90; i += 2) mieux.push(-i);
  const choix = (tenir ? mieux.filter((n) => n >= avant) : mieux).map(essai).reduce((a, b) => (b.cout < a.cout ? b : a)), pousser = (x, p) => { if (p) x.style.marginTop = parseFloat(getComputedStyle(x).marginTop) + p + 'px'; };
  if (choix.n) ac.style.setProperty('--retrait', choix.n + 'px');
  choix.pousses.forEach((p, i) => pousser(groupes[i].x, p));
  if (!page) return; // premier passage : la suite n'est pas encore lue
  const suite = lignes(page, 0), coupee = (p) => suite.some((k) => k.bas + p > bas && k.haut + p < ecran), essais = Array.from({ length: 36 }, (_, i) => i * 4);
  // Le pointillé et le bloc de couleur qui suivent : vus pour de bon, ou pas du tout. Jamais un liseré ni un bout de trait autour de la barre.
  const bloc = page.firstElementChild, trait = page.getBoundingClientRect().top + y, debut = bloc ? bloc.getBoundingClientRect().top + y : 0;
  const lisere = (p) => (debut + p > innerHeight - 44 && debut + p < innerHeight) || (trait + p > bas && trait + p < innerHeight);
  const marge = essais.find((p) => !coupee(p) && !lisere(p)) ?? essais.find((p) => !coupee(p));
  pousser(page, marge || 0);
}
