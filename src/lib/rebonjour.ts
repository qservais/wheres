// « Rebonjour ! » (espace fine insécable devant le point d'exclamation, comme « J’y retourne ! ») : un second tampon confirmé sur place dans le même café, le même jour (Bruxelles), au moins 2 h après le premier.
// Partagé par le serveur (règle et rendu initial) et par la fiche, qui relit l'état à chaque ouverture de la feuille : l'heure a tourné.
import { hour } from './hours';

export const REBONJOUR = 'rebonjour';
export const REBONJOUR_GAP_MS = 120 * 60_000;
export const REBONJOUR_FAIL = 'On n’a pas pu confirmer ton retour. Ton premier tampon reste dans ton passeport.';

const TZ = 'Europe/Brussels';
const day = (ms: number) => new Date(ms).toLocaleDateString('en-CA', { timeZone: TZ });
const clock = (ms: number) => hour(new Date(ms).toLocaleTimeString('en-GB', { timeZone: TZ, hour: '2-digit', minute: '2-digit' }));

/** early : trop tôt ; tomorrow : les 2 h tombent après minuit ; ready : on peut retamponner ; held : sticker déjà gagné ; stale : minuit est passé, la fiche est à relire. */
export type BackState = 'early' | 'tomorrow' | 'ready' | 'held' | 'stale';

/** `first` : heure du premier tampon confirmé du jour, en ms. */
export function backState(first: number, held: boolean, now = Date.now()): BackState {
  if (day(now) !== day(first)) return 'stale';
  if (held) return 'held';
  if (now - first >= REBONJOUR_GAP_MS) return 'ready';
  return day(first + REBONJOUR_GAP_MS) === day(first) ? 'early' : 'tomorrow';
}

/** Titre et texte de la feuille. `go` : le bouton « Tamponner à nouveau » ; `journal` : le lien vers le journal. */
export function backCopy(state: BackState, first: number): { title: string; text: string; go?: true; journal?: true } {
  if (state === 'ready') return { title: 'Tiens, te revoilà !', text: 'Ta position est lue une fois, au clic, pour vérifier que tu es au comptoir, puis oubliée.', go: true };
  if (state === 'held') return { title: 'Rebonjour !', text: 'Tu as déjà tamponné ici aujourd’hui. Ton passeport compte une visite par café et par jour.', journal: true };
  if (state === 'early') return { title: 'Déjà tamponné', text: `Tu as déjà tamponné ici à ${clock(first)}. Repasse à partir de ${clock(first + REBONJOUR_GAP_MS)} pour gagner « Rebonjour ! ».` };
  return { title: 'Déjà tamponné', text: 'Tu as ton tampon du jour. Pour gagner « Rebonjour ! », il faut deux tampons le même jour, espacés d’au moins 2 h. Tente ta chance une autre fois !' };
}
