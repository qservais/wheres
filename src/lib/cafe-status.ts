// Statut d'un café pour un membre, tiré de la vraie donnée (visits.confirmation, visits.retro, favorites) : jamais déduit de l'affichage.
// Les noms suivent StatusChip : un souvenir ou une visite déclarée n'est jamais présenté comme confirmé.
export type CafeStatus = 'confirmed' | 'declared' | 'souvenir' | 'saved';

const RANK: Record<CafeStatus, number> = { saved: 0, souvenir: 1, declared: 2, confirmed: 3 };

/** Statut d'un passage : sur place, noté, ou souvenir. */
export const visitStatus = (v: { confirmation: string; retro?: string | null }) => (v.confirmation === 'confirmed' ? 'confirmed' : v.retro ? 'souvenir' : 'declared');

/** Sur place > visite déclarée > souvenir > « À visiter » (favori). */
export function cafeStatuses(visits: { cafeId: string; confirmation: string; retro?: string | null }[], favoriteIds: Iterable<string>): Map<string, CafeStatus> {
  const m = new Map<string, CafeStatus>();
  for (const id of favoriteIds) m.set(id, 'saved');
  for (const v of visits) {
    const s: CafeStatus = visitStatus(v);
    const cur = m.get(v.cafeId);
    if (!cur || RANK[s] > RANK[cur]) m.set(v.cafeId, s);
  }
  return m;
}

/** Libellés des étiquettes sur une carte de café (StatusChip parle de la visite seule, ici on nomme le café). */
export const STATUS_LABEL: Record<CafeStatus, string> = { confirmed: 'Visité · sur place', declared: 'Visite notée', souvenir: 'Souvenir', saved: 'À visiter' };

export const isVisited = (s: CafeStatus | undefined) => s === 'confirmed' || s === 'declared' || s === 'souvenir';

/** Sous la barre du passeport d'une ville (fiche café) : rendu par le serveur, puis par le script après une visite. Jamais « Encore 0 ». */
export const leftHint = (left: number) => (left <= 0 ? 'Ville complète' : left === 1 ? 'Plus qu’un café à découvrir' : `Encore ${left} cafés à découvrir`);

/**
 * « Dernier passage le 12 mars » : la date de visite la plus récente (pas la date de saisie), null si aucun passage n'est daté.
 * Un souvenir au mois se dit « en mars » ; l'année n'apparaît que si ce n'est pas celle d'aujourd'hui ; « daté » dès qu'un souvenir sans date existe aussi.
 */
export function lastVisitLine(visits: { on: string; retro?: string | null }[], today: string): string | null {
  // À date égale, le jour précis l'emporte sur le mois.
  const last = visits.filter((v) => v.retro !== 'unknown').sort((a, b) => b.on.localeCompare(a.on) || Number(a.retro === 'month') - Number(b.retro === 'month'))[0];
  if (!last) return null;
  const [y, m, d] = last.on.split('-').map(Number);
  const month = new Date(Date.UTC(y, m - 1, 1)).toLocaleDateString('fr-BE', { month: 'long', timeZone: 'UTC' });
  const when = `${last.retro === 'month' ? 'en' : `le ${d === 1 ? '1er' : d}`} ${month}${last.on.slice(0, 4) === today.slice(0, 4) ? '' : ` ${y}`}`;
  return `Dernier passage ${visits.some((v) => v.retro === 'unknown') ? 'daté ' : ''}${when}`;
}
