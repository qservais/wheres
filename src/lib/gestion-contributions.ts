import type { IconName } from '../components/Icon.astro';
import { OPS_ACTOR } from '../domain/audit';
import type { ContributionKind, Payload } from '../domain/contributions';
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
export const warningOf = (p: Payload) => WARNING[p.kind === 'closure' ? `closure.${p.state}` : p.kind === 'address' ? 'address.same' : p.kind === 'photo' ? `photo.${p.use}` : p.kind];
/** « Corriger, puis valider » : les sujets qui s'écrivent sur la fiche. */
export const correctable = (p: Payload) => ['hours', 'exception', 'closure', 'address', 'attribute'].includes(p.kind) || (p.kind === 'photo' && p.use === 'gallery');
export const screenName = (p: Payload, cafe?: string) => cafe ?? (p.kind === 'new_place' ? p.name : 'Café retiré du guide');
export const actorName = (actor: string | null, me: string) => (actor === me ? 'toi' : actor === OPS_ACTOR ? 'Claude' : 'la rédaction');
/** Une ligne du tableau « avant, après », avec les mots et les dates du site. */
export const cells = (kind: ContributionKind, p: Payload, r: { label: string | null; before: string; after: string }) => ({
  label: r.label ? frDates(r.label) : t('fr', p.kind === 'attribute' ? `contrib.attr.${p.attribute}` : `contrib.kind.${kind}`), before: frDates(r.before), after: p.kind === 'attribute' ? r.after.split(' : ')[1] : frDates(r.after), changed: r.before !== r.after,
});
export const undoNote = (p: Payload, published: boolean) => `${p.kind === 'photo' && published ? 'La photo quitte la fiche. Tu peux la remettre pendant 90 jours.' : p.kind === 'new_place' || p.kind === 'other' ? 'La fiche du café ne bouge pas.' : 'La fiche reprend sa valeur d’avant.'} Les stickers du membre restent.`;
