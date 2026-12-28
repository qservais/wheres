// Le relevé de woffees (livret d'épargne) et ce qui en rapporte, tels que le portefeuille et la Boutique les montrent. Lecture seule.
import type { Db } from '../db/client';
import { offerText } from '../lib/offers';
import { ownedSticker } from '../lib/stickers';
import { evaluateBadges } from './badges';
import { listVisits } from './collection';
import { myRedemptions } from './shop';
import { STREAK_TIERS } from './streak';
import { ledger, WOFFEE_RULES as R } from './woffees';

/** Ce qui rapporte des woffees, et combien. */
export const gainRules = (): [number, string][] => [
  [R.firstConfirmedVisit, 'Première visite confirmée sur place d’un café'],
  [R.repeatConfirmedVisit, 'Nouvelle visite confirmée du même café, un autre jour'],
  [R.declaredVisit, 'Visite notée, sans confirmation, une fois par café'],
  [R.firstReview, 'Premier avis sur un café'],
  [R.badge, 'Chaque sticker gagné'],
  [R.streak, `Série de ${new Intl.ListFormat('fr').format(STREAK_TIERS.map(String))} semaines avec un café confirmé, une fois par palier`],
  [R.quest, 'Quête de la semaine réussie, une fois par semaine'],
];
export const GAIN_NOTE = 'Un café rapporte au plus une fois par jour. Un « j’aime » ne rapporte rien. Supprimer une visite ou un avis annule ses woffees.';

/** Chaque opération avec son libellé et le solde après elle, de la plus récente à la plus ancienne. Rend aussi les bons, déjà lus pour les libellés. */
export async function loadReleve(db: Db, userId: string) {
  const [{ info }, history, entries, redemptions] = await Promise.all([evaluateBadges(db, userId, new Date(), { award: false }), listVisits(db, userId), ledger(db, userId), myRedemptions(db, userId)]); // badges : libellés seulement
  const visitName = new Map(history.map((v) => [v.id, v.cafeName]));
  const cafeById = new Map(history.map((v) => [v.cafeId, v.cafeName]));
  const offerName = new Map(redemptions.map((r) => [r.id, offerText(r.title)]));
  const refLabel = (reason: string, ref: string) => {
    if (reason === 'badge') return `Sticker ${info[ref]?.family === 'ville' ? `${info[ref].name} (${info[ref].city})` : info[ref]?.name ?? 'obtenu'}`;
    if (reason === 'redemption') return `Échange : ${offerName.get(ref) ?? 'offre'}`;
    if (reason === 'sticker') return `Sticker ${ownedSticker(ref.slice('sticker:'.length))?.info.name ?? 'de la boutique'}`;
    if (reason.startsWith('review')) return reason === 'review' ? 'Avis publié' : 'Avis retiré';
    if (reason === 'streak') return `Série de ${ref.slice('streak:'.length)} semaines`;
    if (reason === 'quest') return 'Quête de la semaine';
    if (reason === 'crown') return `Couronne du comptoir${cafeById.get(ref.slice('crown:'.length)) ? ` chez ${cafeById.get(ref.slice('crown:'.length))}` : ''}`;
    const cafe = visitName.get(ref);
    if (reason === 'visit_reversal') return 'Visite supprimée';
    if (reason === 'retro') return `Souvenir${cafeById.get(ref.slice('retro:'.length)) ? ` de ${cafeById.get(ref.slice('retro:'.length))}` : ''}`;
    if (reason === 'visit_upgrade') return `Présence confirmée${cafe ? ` chez ${cafe}` : ''}`;
    return `Visite${cafe ? ` chez ${cafe}` : ''}`;
  };
  let run = 0;
  const releve = entries.map((e) => ({ ...e, label: refLabel(e.reason, e.ref), solde: (run += e.amount) })).reverse();
  return { releve, solde: run, redemptions };
}
