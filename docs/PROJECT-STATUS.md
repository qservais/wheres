# État du projet

Relevé le 25/12/2026. Ce fichier donne l'essentiel ; l'état à la minute vient de `node scripts/sync.mjs`. On le modifie quand un chantier, un problème ou une version change, pas à chaque PR.

## Versions

| Canal | État |
|---|---|
| Web | en ligne sur wheres.coffee, à jour avec `main` (`node scripts/sync.mjs` dit ce qui reste à déployer). Migrations appliquées jusqu'à 0022 |
| iPhone | 1.0.0, build 36 chez les testeurs (TestFlight). Fiche App Store en préparation, **pas soumise** |
| Android | compile et passe les tests automatiques. Pas publié : pas encore de compte Google Play |

## Chantiers

| Chantier | Référence | État |
|---|---|---|
| Accueil dynamique, site et iPhone | issue 219, PR 257 | développé et testé, pas en ligne. Migration 0023 (additive) à passer avant le déploiement. Attend la revue artistique de ChatGPT, puis l'accord de Quentin pour la mise en ligne et TestFlight |
| Gestion du guide en discutant | `docs/gestion.md` | lots 0 à 4 en service : fiches, photos, nouveaux cafés, offres, contrôle qualité, stickers et notifications. Reste : les limites des quartiers, à montrer sur une carte |
| Collaboration ChatGPT, Claude, Quentin | ce document | mise en place |
| King du comptoir | PR 85 | prêt, éteint, attend la validation des règles. En conflit avec `main` |
| Une seule échelle de texte | PR 89 | prêt, attend l'avis sur les captures |
| Envoi iPhone depuis le Mac | PR 80 | fusionné. Aucun envoi TestFlight sans demande de Quentin |
| Coupon Apple Wallet par bon | `docs/research/2026-12-25-etude-apple-wallet.md` | étude rendue (issue 124). Rien de développé : attend les décisions de Quentin, après les échéances par bon (issue 122) |

## Problèmes connus

- **Vrai iPhone** : fluidité, widgets, Dynamic Island et passage réel près d'un café ne sont pas encore confirmés sur un téléphone. Parcours à dérouler et grille de ce qui est déjà prouvé : `docs/recette-parcours-mobile.md`.
- **Liens** : un lien wheres.coffee reçu par e-mail s'ouvre dans le navigateur, pas dans l'app.
- **Stockage** : le développement et la production partagent le même espace de photos.
- **Guide** : quelques cafés sans horaires ou sans photo ; des fiches restent à vérifier.
- **Gestion** : la page existe, mais l'accès administrateur n'est pas encore ouvert en production.

## Décisions attendues

| Sujet | Recommandation |
|---|---|
| King du comptoir : règles et nom « Couronne des habitués » | tester la mécanique avant d'allumer |
| Typographie (PR 89) | publier |
| Cache des pages publiques | attendre : payant à l'usage, vitesse déjà bonne |
| Stockage de photos séparé pour le développement | oui |
