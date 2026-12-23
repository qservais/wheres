// Variante de partage d'une photo de fiche : `/media/<clé>.og.jpg`, mêmes gardes et même cache que les .webp.
import { media } from './[...key].webp';

export const GET = media('.jpg');
