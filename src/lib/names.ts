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

/** Titre affiché : jamais de retour à la ligne juste après un trait d'union (« BASH- / O »). Ajoute un gluon invisible (U+2060). */
export const keepHyphens = (s: string) => s.replace(/-(?=\S)/g, '-\u2060');
