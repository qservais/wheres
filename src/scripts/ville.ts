// La ville choisie, dans le navigateur : gardée par l'appareil, elle vaut pour l'Accueil, Explorer et la carte. La position n'y décide de rien.
import { navigate } from 'astro:transitions/client';
import { VILLE_COOKIE, VILLE_PARAM } from '../lib/ville';
import { mount } from './screen';

const VUES = 'wc:villes'; // villes dont l'affiche de bienvenue a déjà été vue
const vues = (): string[] => { try { return JSON.parse(localStorage.getItem(VUES) ?? '[]'); } catch { return []; } };
export const vue = (slug: string) => { try { localStorage.setItem(VUES, JSON.stringify([...new Set([...vues(), slug])])); } catch { /* stockage refusé : l'affiche reviendra */ } };

/** Les trois entrées du guide mènent à la ville choisie. Recherche, filtres et tri restent, sauf laissés dans une autre ville. */
function onglets(slug: string) {
  for (const a of document.querySelectorAll<HTMLAnchorElement>(':is(.site-header, body > .dock) a[href]')) {
    if (!/^\/[a-z]{2}\/(explore\/|carte\/)?$/.test(a.pathname)) continue;
    const sp = new URLSearchParams(a.search), la = sp.get(VILLE_PARAM);
    if (la === slug) continue;
    if (!la) sp.set(VILLE_PARAM, slug);
    a.href = `${a.pathname}?${la ? `${VILLE_PARAM}=${slug}` : sp}${a.hash}`;
  }
}
function choisir(slug: string) {
  document.cookie = `${VILLE_COOKIE}=${slug}; path=/; max-age=31536000; samesite=lax${location.protocol === 'https:' ? '; secure' : ''}`;
  onglets(slug);
}

// Écran d'une ville (`data-ville-param` : rempli à partir de deux villes publiées).
mount('[data-ville-param]', (root, gone) => {
  const ici = root.dataset.villeParam!;
  const suivre = () => {
    if (!root.isConnected) return;
    if (new URL(location.href).searchParams.get(VILLE_PARAM) === ici) return choisir(ici);
    // Écran sans ville dans son adresse, parfois rendu par la mémoire du routeur : si on en a choisi une autre entre-temps, c'est elle qu'on ouvre.
    const choisie = new RegExp(`(?:^|; )${VILLE_COOKIE}=([a-z0-9-]+)`).exec(document.cookie)?.[1];
    if (!choisie || choisie === ici || !document.querySelector(`#villes a[data-ville="${choisie}"]`)) return onglets(ici);
    const u = new URL(location.href);
    u.searchParams.set(VILLE_PARAM, choisie);
    navigate(u.pathname + u.search + u.hash, { history: 'replace' });
  };
  suivre();
  document.addEventListener('astro:page-load', suivre, { signal: gone });
});

// « Mes villes » : une ville déjà ouverte ici ne rejoue pas son affiche.
mount('[data-villes]', (sheet) => {
  sheet.addEventListener('click', (e) => {
    const a = (e.target as Element).closest<HTMLAnchorElement>('a[data-ville]');
    if (!a) return;
    if (vues().includes(a.dataset.ville!)) { const u = new URL(a.href); u.searchParams.delete('escale'); a.href = u.href; }
    choisir(a.dataset.ville!);
    sheet.hidePopover();
  }, true);
});
