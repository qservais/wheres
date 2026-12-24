import type { IconName } from '../components/Icon.astro';
import type { ContributionKind } from '../domain/contributions';
import { frDates } from './gestion';
import { t, type MessageKey } from './i18n';

export const KIND_ICON: Record<ContributionKind, IconName> = { hours: 'clock', exception: 'calendar', closure: 'door', address: 'pin', attribute: 'coffee', photo: 'camera', other: 'edit', new_place: 'store' };
/** Résumé d'une proposition, tel que l'écrit le moteur, avec les mots et les dates du site. */
export const says = (kind: ContributionKind, text: string) => frDates(kind === 'attribute' ? text.replace(/^[a-z-]+/, (a) => t('fr', `contrib.attr.${a}` as MessageKey)) : text);
/** Ce qu'il faut savoir avant de valider. */
export const WARNING: Partial<Record<string, string>> = {
  'closure.permanent': 'Il faut une preuve officielle ou deux sources. Les visites et les bons ne bougent pas.',
  'address.same': 'Seule l’adresse écrite change, pas le point sur la carte.',
  'photo.gallery': 'Regarde la photo en plein écran : personne de reconnaissable sans accord.',
  'photo.proof': 'Rien ne sera publié : la photo compte comme une proposition validée.',
  other: 'Rien ne s’écrit tout seul sur la fiche : fais d’abord corriger ce point.',
};
export const ACTION: Record<string, string> = { 'contribution.accepted': 'Validée', 'contribution.refused': 'Refusée', 'contribution.duplicate': 'Regroupée', 'contribution.review': 'Repartie de la fiche actuelle', 'contribution.cancelled': 'Annulée', 'contribution.reopened': 'Remise dans la file' };
