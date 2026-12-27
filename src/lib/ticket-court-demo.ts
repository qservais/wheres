// Journal et tickets entièrement fictifs du prototype de l'issue 151 : aucun membre, aucune adresse, aucun gain réel.
import type { Ticket, TicketStatus } from '../domain/ticket';
import { WOFFEE_RULES as R } from '../domain/woffees';
import type { Passage } from './ticket-court';

/** Le passage simulé : toujours le même instant, donc un seul passage et un seul gain, quoi qu'on touche. */
export const MAINTENANT = '2026-12-26T10:30:00Z';

export const JOURNAL: Passage[] = [
  // Camille, Maison fictive · Centre : un espresso, puis un passage sans boisson (sauté par le rappel).
  { membre: 'camille', adresse: 'maison-centre', le: '2026-12-12T09:10:00Z', boisson: 'espresso' },
  { membre: 'camille', adresse: 'maison-centre', le: '2026-12-19T09:05:00Z', boisson: null },
  // Camille, Atelier fictif : deux passages, jamais de boisson renseignée.
  { membre: 'camille', adresse: 'atelier', le: '2026-12-05T15:00:00Z', boisson: null },
  { membre: 'camille', adresse: 'atelier', le: '2026-12-14T15:20:00Z', boisson: null },
  // Sacha, Maison fictive · Guillemins : un latte, qui ne doit apparaître ni chez Camille ni à l'adresse Centre.
  { membre: 'sacha', adresse: 'maison-guillemins', le: '2026-12-20T11:00:00Z', boisson: 'latte' },
];

export const CAS = {
  premier: { nom: 'Premier passage', membre: 'camille', adresse: 'comptoir', lieu: 'Comptoir fictif' },
  retour: { nom: 'Retour avec boisson', membre: 'camille', adresse: 'maison-centre', lieu: 'Maison fictive · Centre' },
  'sans-boisson': { nom: 'Retour sans boisson', membre: 'camille', adresse: 'atelier', lieu: 'Atelier fictif' },
  'autre-adresse': { nom: 'Autre adresse de la maison', membre: 'camille', adresse: 'maison-guillemins', lieu: 'Maison fictive · Guillemins' },
  'autre-compte': { nom: 'Autre compte', membre: 'sacha', adresse: 'maison-centre', lieu: 'Maison fictive · Centre' },
} as const;
export type Cas = keyof typeof CAS;

export const STATUTS: Record<Exclude<TicketStatus, 'past'>, string> = { confirmed: 'Tamponné', declared: 'Localisation refusée', far: 'Trop loin' };

/** Le même contenu pour les deux tickets : gain, contexte, quête, objectif et avis, comme un vrai passage chargé. */
export function ticketFictif(cas: Cas, statut: TicketStatus): Ticket {
  const { membre, adresse } = CAS[cas];
  const deja = JOURNAL.filter((p) => p.membre === membre && p.adresse === adresse).length;
  const ok = statut === 'confirmed';
  const lines = ok
    ? [deja ? { label: 'Retour confirmé sur place', amount: R.repeatConfirmedVisit } : { label: 'Nouveau café confirmé sur place', amount: R.firstConfirmedVisit }, { label: 'Quête de la semaine', amount: R.quest }]
    : deja ? [] : [{ label: 'Visite notée', amount: R.declaredVisit }];
  return {
    from: 0, to: 0, lines, total: lines.reduce((s, l) => s + l.amount, 0),
    back: false,
    context: [deja ? `Ton ${deja + 1}e passage ici.` : 'Ton 4e café à Liège.'],
    week: ok ? ['Série de 2 semaines\u00a0: semaine validée.', 'Quête de la semaine réussie.'] : [],
    quest: ok ? null : { label: 'deux cafés d’un même quartier.', href: '#', cta: 'Voir la quête' },
    next: { text: 'Encore 1 café pour le sticker Bronze de Liège.', href: '#', cta: 'Explorer' },
    review: R.firstReview,
    visitsHere: deja + 1,
    visit: { id: 'fictif', drink: null, note: null },
    question: null,
    bon: null,
  };
}
