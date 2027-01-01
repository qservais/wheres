// Modules de l'espace de gestion. En ajouter un : une ligne ici, ses pages sous src/pages/[lang]/profil/gestion/<id>/ et ses actions sous
// src/pages/api/gestion/, chacune ouverte par requireAdmin (tests/unit/gestion.test.ts le vérifie). Menu, pastilles et accueil suivent.
import type { Db } from '../db/client';
import type { IconName } from '../components/Icon.astro';
import { pendingContributions } from './contribution-review';

export const MODULES: { id: string; label: string; icon: IconName; /** Une ligne, sur l'accueil de la Gestion. */ desc: string; waiting: (db: Db) => Promise<number> }[] = [
  { id: 'contributions', label: 'Propositions', icon: 'edit', desc: 'Ce que les Éclaireurs signalent, à valider ou à refuser', waiting: pendingContributions },
  { id: 'selections', label: 'Sélections', icon: 'star', desc: 'Le dossier que chaque Accueil met en avant', waiting: async () => 0 },
];
export const waitingCount = async (db: Db) => (await Promise.all(MODULES.map((m) => m.waiting(db)))).reduce((a, b) => a + b, 0);
