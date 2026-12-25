// Toutes les opérations du moteur, dans l'ordre du mode d'emploi (docs/gestion.md).
import { cafeChamp, cafeStatut } from './cafes';
import { annuler, type Operation } from './engine';
import { FICHE_OPS } from './fiches';
import { PHOTO_OPS } from './photos';

export const OPERATIONS: readonly Operation[] = [cafeChamp, cafeStatut, ...FICHE_OPS, ...PHOTO_OPS, annuler];
