// Statut d'un café pour un membre, tiré de la vraie donnée (visits.confirmation, visits.retro, favorites) : jamais déduit de l'affichage.
// Les noms suivent StatusChip : un souvenir ou une visite déclarée n'est jamais présenté comme confirmé.
export type CafeStatus = 'confirmed' | 'declared' | 'souvenir' | 'saved';

const RANK: Record<CafeStatus, number> = { saved: 0, souvenir: 1, declared: 2, confirmed: 3 };

/** Sur place > visite déclarée > souvenir > « À visiter » (favori). */
export function cafeStatuses(visits: { cafeId: string; confirmation: string; retro?: string | null }[], favoriteIds: Iterable<string>): Map<string, CafeStatus> {
  const m = new Map<string, CafeStatus>();
  for (const id of favoriteIds) m.set(id, 'saved');
  for (const v of visits) {
    const s: CafeStatus = v.confirmation === 'confirmed' ? 'confirmed' : v.retro ? 'souvenir' : 'declared';
    const cur = m.get(v.cafeId);
    if (!cur || RANK[s] > RANK[cur]) m.set(v.cafeId, s);
  }
  return m;
}

/** Libellés des étiquettes sur une carte de café (StatusChip parle de la visite seule, ici on nomme le café). */
export const STATUS_LABEL: Record<CafeStatus, string> = { confirmed: 'Visité · sur place', declared: 'Visite déclarée', souvenir: 'Souvenir', saved: 'À visiter' };

export const isVisited = (s: CafeStatus | undefined) => s === 'confirmed' || s === 'declared' || s === 'souvenir';
