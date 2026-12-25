// Toutes les opérations du moteur, dans l'ordre du mode d'emploi (docs/gestion.md).
import { cafeChamp, cafeStatut } from './cafes';
import { annuler, type Operation } from './engine';
import { PHOTO_OPS } from './photos';

export const OPERATIONS: readonly Operation[] = [cafeChamp, cafeStatut, ...PHOTO_OPS, annuler];
