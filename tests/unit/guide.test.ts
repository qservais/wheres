import { describe, expect, it } from 'vitest';
import { isDue, stepsFor } from '../../src/scripts/guide';

const phone = { alerts: true, alertsOn: false, located: null as boolean | null, reminder: true, reminderOn: false };
describe('étapes du guide selon le téléphone', () => {
  it.each([
    ['iPhone, position pas encore demandée', phone, 'alerts'],
    ['iPhone, position accordée', { ...phone, located: true }, 'alerts'],
    ['iPhone, position refusée', { ...phone, located: false }, undefined],
    ['iPhone, alertes déjà actives', { ...phone, located: true, alertsOn: true }, undefined],
    ['Android : le rappel, jamais la proximité', { ...phone, alerts: false }, 'reminder'],
    ['Android, rappel déjà actif', { ...phone, alerts: false, reminderOn: true }, undefined],
    ['ancienne coque sans rien', { ...phone, alerts: false, reminder: false }, undefined],
  ])('%s', (_, p, extra) => expect(stepsFor(p)).toEqual(['start', 'explore', 'passport', 'collection', ...(extra ? [extra] : []), 'finish']));
});

describe('à qui le présenter', () => {
  const fresh = { path: '/fr/', member: false, keys: [], saved: null, shown: false };
  it.each([
    ['première ouverture sur l’accueil', fresh, true],
    ['reprise après interruption', { ...fresh, keys: ['wc:app:guide', 'wc:intro:v1:seen'], saved: {} }, true],
    ['lien vers une fiche', { ...fresh, path: '/fr/belgique/liege/mapa/' }, false],
    ['accueil avec un paramètre ou une ancre', { ...fresh, path: '/fr/?connecte=1' }, false],
    ['membre', { ...fresh, member: true }, false],
    ['ancien écran d’autorisations déjà vu', { ...fresh, keys: ['wc:app:nearby-asked'] }, false],
    ['préférence déjà réglée', { ...fresh, keys: ['wc:app:daily'] }, false],
    ['app Android déjà ouverte', { ...fresh, keys: ['wc:intro:v1:seen'] }, false],
    ['déjà montré à ce lancement', { ...fresh, shown: true }, false],
    ['terminé', { ...fresh, saved: { end: 'fini' as const } }, false],
    ['passé', { ...fresh, saved: { end: 'passe' as const } }, false],
  ])('%s', (_, o, due) => expect(isDue(o)).toBe(due));
});
