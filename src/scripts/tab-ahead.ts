// Onglets préparés d'avance, pour Safari et l'app iPhone : WebKit ne prérend rien (Speculation Rules de Base.astro) et chaque onglet attendait le serveur.
// La page est lue une fois au calme et rangée dans le cache du navigateur (le middleware l'y autorise pour cet en-tête) : au toucher, elle est déjà là.
// Rien de périmé après une action : le serveur change alors le cookie wc_rev, et une page rangée sous un autre cookie n'est plus servie (Vary: Cookie).
export const AHEAD = 'x-wc-ahead';

export function prepareTabs() {
  if ('prerendering' in document) return; // Chrome prérend. WebKit répond oui à supports('speculationrules') sans rien préparer.
  const run = async () => {
    const urls = new Set([...document.querySelectorAll<HTMLAnchorElement>('.tab, .mtab')].map((a) => a.pathname).filter((p) => p !== location.pathname));
    for (const u of urls) {
      if (document.hidden) return;
      const html = await fetch(u, { headers: { [AHEAD]: '1' } }).then((r) => (r.ok ? r.text() : ''), () => '');
      // Ses feuilles de style aussi : elles bloquent le premier affichage.
      for (const [href] of html.matchAll(/\/_astro\/[^"']+\.css/g)) fetch(href).catch(() => {});
    }
  };
  // Après la page elle-même : ses photos passent d'abord.
  const later = () => setTimeout(run, 400);
  if (document.readyState === 'complete') later(); else addEventListener('load', later, { once: true });
  addEventListener('pageshow', (e) => { if (e.persisted) later(); });
}
