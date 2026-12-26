// Prototype privé (issue 152) : horaires de DÉMONSTRATION, figés, posés sur de vraies fiches du guide. Rien ici n'est un horaire réel,
// et rien ne quitte la page /dev/mon-liege/, servie en dev seulement.
import type { Times } from './open-status';
import type { GuestCafe } from './selection';

/** Le prototype vit à une heure fixe : mercredi 30 décembre 2026, 14 h à Bruxelles. */
export const DEMO_NOW = new Date('2026-12-30T13:00:00Z');
const every = (o: string, c: string): Times => ({ h: [0, 1, 2, 3, 4, 5, 6].map((d) => [d, o, c]), x: [] });
const USUAL = every('09:00', '18:00');

/** Ce qui a changé dans le guide après la création du lien : rien, l'horaire de la première adresse, ou la fermeture de la deuxième. */
export const APRES = { horaires: 'Un horaire a changé', fermeture: 'Une adresse a fermé' } as const;
export type Apres = keyof typeof APRES | '';

export const demoCafe = (slug: string, index: number, apres: Apres): GuestCafe => ({
  slug,
  status: apres === 'fermeture' && index === 1 ? 'closed' : 'published',
  times: apres === 'horaires' && index === 0 ? every('09:00', '13:00') : USUAL,
});
