// Prototype privé (issue 150) : horaires et services de DÉMONSTRATION, figés, posés sur de vraies fiches du guide (nom, photo, rue).
// Rien ici n'est un horaire réel et rien ne quitte la page /dev/creneau/, servie en dev seulement.
import type { Service } from './creneau';
import type { Times } from './open-status';

/** Le prototype vit un jour fixe : « demain » est le jeudi 31 décembre, puis vient un férié (1er janvier). */
export const DEMO_TODAY = '2026-12-30';
const every = (...s: [string, string][]): Times['h'] => [0, 1, 2, 3, 4, 5, 6].flatMap((d) => s.map(([o, c]) => [d, o, c] as Times['h'][number]));
const cafe = (service: Service, h: Times['h'], x: Times['x'] = []) => ({ service, times: { h, x } });

export const DEMO: Record<string, { service: Service; times: Times }> = {
  'grain-liege': cafe('place', every(['10:00', '17:00']), [['2027-01-01', '11:00', '16:00']]), // le seul à avoir annoncé son 1er janvier
  'darius-cafe': cafe('place', every(['09:00', '14:30'])), // ferme au milieu du créneau de 14 h
  'kawa-liege': cafe('place', every(['09:00', '14:00'], ['14:30', '18:00'])), // pause
  'cafes-ubuntu': cafe('place', every(['09:00', '14:30'], ['14:30', '18:00'])), // deux plages qui se touchent
  'posi-liege': cafe('place', every(['07:00', '15:00'])), // finit à 15 h pile ; seul ouvert à 7 h
  'get-your-mug-carmes': cafe('place', every(['10:00', '18:00'])), // deux adresses d'une même maison,
  'get-your-mug-guillemins': cafe('place', every(['10:00', '14:00'])), // jugées chacune pour elle
  'le-cappuccino-1971': cafe('place', every(['09:00', '18:00'])),
  'corta-coffee': cafe('emporter', every(['08:00', '18:00'])),
  '8grams-store': cafe('boutique', every(['10:00', '18:00'])),
  'joie-social-club': cafe(null, every(['09:00', '18:00'])), // on ne sait pas si on peut s'y asseoir
  'chez-moi-cafe-bar': cafe('place', every(['18:00', '01:00'])), // traverse minuit
};
