// Prototype de l'issue 151, servi en dev uniquement : « Comme la dernière fois ? » sur un ticket de passage plus court.
// Calcul pur, sans base : rien ici n'écrit ni ne lit une visite réelle.
import { DRINKS, type Drink } from '../domain/collection';

/** Une ligne du journal privé : qui, à quelle adresse (jamais la maison), quand (ISO), et la boisson si elle a été renseignée. */
export interface Passage { membre: string; adresse: string; le: string; boisson: Drink | null }

/**
 * La dernière boisson que CE membre a renseignée à CETTE adresse avant `avant`. Un passage sans boisson est sauté.
 * `le` et `avant` se comparent comme du texte : des dates ISO en UTC, de même forme (à l'intégration, comparer les dates de la base).
 * Rien ne vient d'une autre adresse (même maison) ni d'un autre membre. « Autre » ne nomme rien : pas de rappel, on ne devine pas.
 */
export function derniereBoisson(journal: readonly Passage[], membre: string, adresse: string, avant: string): Drink | null {
  let last: Passage | undefined;
  for (const p of journal) if (p.boisson && p.membre === membre && p.adresse === adresse && p.le < avant && (!last || p.le > last.le)) last = p;
  return !last || last.boisson === 'autre' ? null : last.boisson;
}

/** « un espresso », « un café filtre » : toutes les boissons de la liste prennent « un ». */
export const unVerre = (d: Drink) => `un ${DRINKS[d].toLowerCase()}`;
