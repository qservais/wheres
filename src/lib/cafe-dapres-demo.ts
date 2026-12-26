import type { Prep } from './cafe-dapres';

// Démonstration seulement : personnes, comptoirs et propos inventés. Aucun café ni barista réel, personne n'a été contacté.
const ok = { diffusion: 'ok', quote: 'ok', photo: 'ok' } as const;
export const DEMO: Prep[] = [
  { id: 'a', person: 'Alix', role: 'barista fictive', home: 'Comptoir Alpha', next: 'Comptoir Bravo', drink: 'un filtre du moment', reason: 'Le café change chaque semaine et on lui dit toujours d’où il vient.', quote: 'Je ne regarde même plus la carte, je demande ce qu’ils ont ouvert le matin.', credit: 'Photo : crédit à venir', auth: ok },
  { id: 'b', person: 'Bao', role: 'barista fictif', home: 'Comptoir Bravo', next: 'Comptoir Charlie', drink: 'un cortado', reason: 'Servi court, au comptoir, sans attendre.', quote: 'C’est le seul endroit où je bois mon café debout et où j’ai quand même l’impression d’avoir fait une pause.', credit: 'Photo : crédit à venir', auth: ok },
  { id: 'c', person: 'Carmen', role: 'torréfactrice fictive', home: 'Comptoir Charlie', next: 'Comptoir Delta', drink: 'un espresso tonic', reason: 'Pour la terrasse, dès qu’il fait beau.', quote: 'Je n’en fais jamais chez moi, alors j’y vais pour ça.', credit: 'Photo : crédit à venir', auth: ok },
];

// Les cas à relire : chacun retire une autorisation, rien ne vient la remplacer.
export const CASES = {
  refus: { label: 'Citation refusée', change: (p: Prep[]) => p.map((x) => (x.id === 'a' ? { ...x, auth: { ...x.auth, quote: 'refus' as const } } : x)) },
  photo: { label: 'Photo indisponible', change: (p: Prep[]) => p.map((x) => (x.id === 'b' ? { ...x, credit: undefined, auth: { ...x.auth, photo: 'attente' as const } } : x)) },
  retrait: { label: 'Étape retirée', change: (p: Prep[]) => p.map((x) => (x.id === 'b' ? { ...x, auth: { ...x.auth, diffusion: 'refus' as const } } : x)) },
  vide: { label: 'Aucun accord', change: (p: Prep[]) => p.map((x) => ({ ...x, auth: { diffusion: 'attente' as const, quote: 'attente' as const, photo: 'attente' as const } })) },
} satisfies Record<string, { label: string; change: (p: Prep[]) => Prep[] }>;
