// Carte relevée d'un café : les deux lectures que la fiche web et le contrat de l'app partagent.
import type { CafeMenu } from '../db/schema';

/** Certaines sources disent ce qui se sert, sans aucun prix : le titre ne promet alors rien de plus (« Au menu » au lieu de « Les prix »). */
export const menuPriced = (menu: CafeMenu) => menu.sections.some((s) => s.items.some((i) => i.price != null));

/** « Le matin (8 h 30 à 11 h 30) » : la précision passe en petit sous le nom, et une heure ne se coupe pas en bout de ligne. */
export const splitSection = (name: string): { name: string; detail?: string } => {
  const m = /^(.+?)\s*\((.+)\)$/.exec(name);
  return m ? { name: m[1], detail: m[2].replace(/(\d) h(?: (\d))?/g, (_, a, b) => `${a}\u00a0h${b ? `\u00a0${b}` : ''}`) } : { name };
};
