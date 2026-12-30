// La ville consultée : distincte de la position du téléphone et de la ville du passeport. Fonctions pures.
export const VILLE_PARAM = 'ville';
/** Dernier choix explicite, posé par le navigateur. Le serveur ne le lit que pour un membre : la page d'un invité ne dépend d'aucun cookie. */
export const VILLE_COOKIE = 'wc_ville';

/** Choix demandé, sinon dernier choix explicite, sinon ville de repli (celle que le membre fréquente), sinon la plus fournie.
 *  `choisie` : l'édition vient d'un choix, pas d'un défaut. Une ville inconnue ou retirée ne bloque jamais la page. */
export function villeConsultee<T extends { slug: string; cafes: number }>(villes: T[], { asked, saved, fallback }: { asked?: string | null; saved?: string | null; fallback?: string | null } = {}) {
  const open = villes.filter((v) => v.cafes > 0), of = (slug?: string | null) => (slug ? open.find((v) => v.slug === slug) : undefined);
  const choix = of(asked) ?? of(saved);
  const ville = choix ?? of(fallback) ?? open.reduce<T | undefined>((a, b) => (a && a.cafes >= b.cafes ? a : b), undefined);
  return ville ? { ville, choisie: !!choix, plusieurs: open.length > 1 } : null;
}

/** L'adresse d'une page pour une ville. Une seule ville publiée : l'adresse reste nue. */
export const avecVille = (path: string, slug: string, plusieurs: boolean) => {
  if (!plusieurs) return path;
  const [base, query = ''] = path.split('?'), sp = new URLSearchParams(query);
  sp.set(VILLE_PARAM, slug);
  return `${base}?${sp}`;
};
