/**
 * Nom d'affichage d'un café : « Baliô Café (rue Hors-Château) » → titre « Baliô Café », antenne « rue Hors-Château ».
 * Présentation seulement : les données, le <title> et le JSON-LD gardent le nom complet.
 */
export function splitCafeName(name: string): { main: string; branch: string | null } {
  const m = /^(.+?)\s*\(([^()]+)\)\s*$/.exec(name);
  return m ? { main: m[1], branch: m[2].trim() } : { main: name, branch: null };
}

const plain = (s: string) => ` ${s.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim()} `;
/** L'antenne ne dit rien de plus que l'adresse (« rue des Guillemins » pour « Rue des Guillemins 106 ») : l'adresse seule suffit. */
export const branchInAddress = (branch: string, address: string) => plain(address).includes(plain(branch));

/** Une adresse parmi celles d'une même maison : l'antenne si elle dit quelque chose de plus que l'adresse, sinon l'adresse seule. */
export function addressLabel(c: { name: string; address: string }) {
  const { branch } = splitCafeName(c.name), named = !!branch && !branchInAddress(branch, c.address);
  return { label: named ? branch : c.address, detail: named ? c.address : null };
}

/** Titre affiché : jamais de retour à la ligne juste après un trait d'union (« BASH- / O »). Ajoute un gluon invisible (U+2060). */
/** La longueur qui règle la taille d'un nom à l'affiche : tout le nom s'il est court, sinon son mot le plus long ou la moitié du nom, qui se lit sur deux lignes. */
export const lettres = (nom: string, parMot = false) => Math.max(...nom.split(' ').map((m) => m.length), nom.length > 12 ? Math.ceil(nom.length / 2) + 1 : parMot ? 0 : nom.length);
/** Un nom long sur une étiquette : la coupure la plus égale, pour que le papier s'arrête où le texte s'arrête (« Les Cafés / Meers »). */
export function lignesNom(nom: string): string[] {
  const mots = nom.split(' ');
  if (nom.length <= 12 || mots.length < 2) return [nom];
  const deux = mots.slice(1).map((_, i) => [mots.slice(0, i + 1).join(' '), mots.slice(i + 1).join(' ')]), long = (l: string[]) => Math.max(...l.map((x) => x.length));
  return deux.reduce((a, b) => (long(b) <= long(a) ? b : a)); // à égalité, la ligne du haut est la plus longue
}
/** `--n`, et `--l` pour un nom assez court pour tenir sur la ligne de son bouton (accueil.css, .id-infos h2). */
export const mesure = (nom: string) => `--n:${lettres(nom, true)}${nom.length <= 12 ? `;--l:${nom.length}` : ''}`;
export const keepHyphens = (s: string) => s.replace(/-(?=\S)/g, '-\u2060');
