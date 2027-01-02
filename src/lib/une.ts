// La une de l'Accueil : quelle situation ouvre la page, et l'adresse du magazine. Fonctions pures, les mêmes pour le site et l'app.
import { opensOn, type Times } from './open-status';
import { PAUSE } from './habitudes';
import type { CafeBadge } from '../domain/cafe-badges';

export type Une = 'escale' | 'carnet' | 'dhab' | 'magazine';

/** Première situation utile : arrivée dans une ville, tampon tout frais dans cette ville, habitude fiable, magazine.
 *  « À deux pas » n'est pas ici : elle se calcule sur l'appareil, après « Autour de moi ». */
export function choisirUne({ escale, tampon, dhab, now }: { escale: boolean; tampon: Date | null; dhab: boolean; now: Date }): Une {
  if (escale) return 'escale';
  const since = tampon ? +now - +tampon : -1;
  if (since >= 0 && since < PAUSE * 60_000) return 'carnet';
  return dhab ? 'dhab' : 'magazine';
}

/** Mélange stable d'une chaîne (FNV-1a) : le même ordre partout, sans hasard. */
export function melange(s: string) {
  let h = 0x811c9dc5;
  for (let i = 0; i < s.length; i++) h = Math.imul(h ^ s.charCodeAt(i), 0x01000193) >>> 0;
  return h;
}
const jours = (day: string) => Date.parse(`${day}T00:00:00Z`) / 864e5; // le 1er janvier 1970, jour 0, est un jeudi
/** Semaines entières depuis un lundi : change le lundi, sans retour à zéro au Nouvel An. */
export const semaine = (day: string) => Math.floor((jours(day) + 3) / 7);
/** « N° 01 » : le numéro ISO de la semaine. */
export function numero(day: string) {
  const d = new Date(`${day}T12:00:00Z`), thursday = new Date(+d + (3 - ((d.getUTCDay() + 6) % 7)) * 864e5);
  return Math.floor((+thursday - Date.UTC(thursday.getUTCFullYear(), 0, 1)) / (7 * 864e5)) + 1;
}

export interface UneCafe { id: string; name: string; quartier: string | null; status: string; tags: string[]; photo: { maison?: boolean } | null; times: Times | null; badges?: CafeBadge[] }

const DEPART = 4; // où commence le tour : The Coffee, encore ouvert, le jour où la règle entre en vigueur (02/01/2027)
const BLOC = 28; // jours : la une de la veille se retrouve en rejouant depuis un départ commun à quatre semaines de suite, pour que deux jours voisins s'accordent
/** Les adresses du magazine pour ce jour, la première d'abord. Publiées et photographiées ; celles qui ouvrent ce jour-là passent devant,
 *  et parmi elles celles dont la couverture est une photo de Quentin (02/01/2027) : les autres ne viennent qu'à défaut.
 *  Une adresse par jour, à tour de rôle ; jamais la même deux jours de suite, sauf si tout le reste est fermé : celle qui a manqué son tour passe alors. */
export function magazine<T extends UneCafe>(cafes: T[], day: string): T[] {
  const tour = cafes.filter((c) => c.status === 'published' && c.photo).sort((a, b) => melange(a.id) - melange(b.id) || a.id.localeCompare(b.id));
  if (!tour.length) return [];
  const n = jours(day), rangs = [tour.filter((c) => c.photo?.maison), tour.filter((c) => !c.photo?.maison)];
  const opens = (c: T, date: string) => !!c.times && opensOn(c.times, date);
  let veille: T | undefined;
  for (let j = Math.floor(n / BLOC - 0.5) * BLOC; ; j++) {
    const date = new Date(j * 864e5).toISOString().slice(0, 10), tours = rangs.map((l) => { const at = (j + DEPART) % l.length; return [...l.slice(at), ...l.slice(0, at)]; }), ordre = tours.flat();
    // Déjà là hier : la dernière du tour, celle qui a manqué son jour. Sans tout lire : un mois de jours à chaque page.
    const choisir = (ok: (c: T) => boolean) => {
      for (const l of tours) { const c = l.find(ok), autre = c === veille ? l.findLast((x) => x !== veille && ok(x)) : c; if (autre) return autre; }
      return ordre.find(ok);
    };
    const first = choisir((c) => opens(c, date)) ?? choisir(() => true)!; // un férié sans horaires confirmés : personne n'ouvre pour sûr
    if (j === n) { const ouverts = new Set(ordre.filter((c) => opens(c, date))), reste = ordre.filter((c) => c !== first); return [first, ...reste.filter((c) => ouverts.has(c)), ...reste.filter((c) => !ouverts.has(c))]; }
    veille = first;
  }
}

const BADGES: Record<CafeBadge, string> = { new: 'Nouveau dans le guide', institution: 'Une institution', popular: 'Chouchou du coin' };
const TAGS: [string, string][] = [['torrefaction', 'Torréfie sur place'], ['patisserie', 'Café et pâtisseries'], ['matcha', 'On y sert du matcha'], ['brunch', 'On y brunche'], ['terrasse', 'Une terrasse'], ['specialty', 'Café de spécialité']];
/** L'angle éditorial : un fait de la fiche, jamais une impression ni un superlatif. */
export function angle(c: Pick<UneCafe, 'badges' | 'tags' | 'quartier'>) {
  const [badge] = c.badges ?? [];
  if (badge) return BADGES[badge];
  return TAGS.find(([t]) => c.tags.includes(t))?.[1] ?? (c.quartier ? `Quartier ${c.quartier}` : 'Dans le guide');
}
