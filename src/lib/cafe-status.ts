// Statut d'un café pour un membre, tiré de la vraie donnée (visits.confirmation, favorites) : jamais déduit de l'affichage.
export type CafeStatus = 'confirmed' | 'declared' | 'saved';

/** Visite confirmée > visite déclarée > « À visiter » (favori). */
export function cafeStatuses(visits: { cafeId: string; confirmation: string }[], favoriteIds: Iterable<string>): Map<string, CafeStatus> {
  const m = new Map<string, CafeStatus>();
  for (const id of favoriteIds) m.set(id, 'saved');
  for (const v of visits) if (m.get(v.cafeId) !== 'confirmed') m.set(v.cafeId, v.confirmation === 'confirmed' ? 'confirmed' : 'declared');
  return m;
}

/** Libellés des chips sur une carte de café (StatusChip parle de la visite seule, ici on nomme le café). */
export const STATUS_LABEL: Record<CafeStatus, string> = { confirmed: 'Visite confirmée', declared: 'Visite déclarée', saved: 'À visiter' };

export const isVisited = (s: CafeStatus | undefined) => s === 'confirmed' || s === 'declared';
