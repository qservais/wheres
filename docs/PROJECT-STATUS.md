# État du projet

Relevé le 24/12/2026. Ce fichier donne l'essentiel ; l'état à la minute vient de `node scripts/sync.mjs`. On le modifie quand un chantier, un problème ou une version change, pas à chaque PR.

## Versions

| Canal | État |
|---|---|
| Web | en ligne sur wheres.coffee, déployé jusqu'à la PR 93. Les PR suivantes ne contiennent que des données ou de la documentation |
| iPhone | 1.0.0, build 36 chez les testeurs (TestFlight). Fiche App Store en préparation, **pas soumise** |
| Android | compile et passe les tests automatiques. Pas publié : pas encore de compte Google Play |

## Chantiers

| Chantier | Référence | État |
|---|---|---|
| Gestion du guide en discutant | branche `docs/gestion-conversationnelle` | conception écrite, à valider avant de coder |
| Collaboration ChatGPT, Claude, Quentin | ce document | mise en place |
| King du comptoir | PR 85 | prêt, éteint, attend la validation des règles. En conflit avec `main` |
| Une seule échelle de texte | PR 89 | prêt, attend l'avis sur les captures |
| Envoi iPhone depuis le Mac | PR 80 | prêt, fusion suspendue par Quentin |

## Problèmes connus

- **Vrai iPhone** : fluidité, widgets, Dynamic Island et passage réel près d'un café ne sont pas encore confirmés sur un téléphone.
- **Liens** : un lien wheres.coffee reçu par e-mail s'ouvre dans le navigateur, pas dans l'app.
- **Stockage** : le développement et la production partagent le même espace de photos.
- **Guide** : quelques cafés sans horaires ou sans photo ; des fiches restent à vérifier.
- **Gestion** : la page existe, mais l'accès administrateur n'est pas encore ouvert en production.
- **Documents datés** : `mobile/README.md` dit que rien ne se compile sur le Mac et que les builds partent de GitHub. C'est faux depuis le 24/12/2026 ; la PR 80 le corrige.

## Décisions attendues

| Sujet | Recommandation |
|---|---|
| Conception des outils de gestion | valider, puis lot 0 |
| King du comptoir : règles et nom « Couronne des habitués » | tester la mécanique avant d'allumer |
| Typographie (PR 89) | publier |
| Conditions d'un bon figées au moment de l'échange | oui, petite migration |
| Cache des pages publiques | attendre : payant à l'usage, vitesse déjà bonne |
| Stockage de photos séparé pour le développement | oui |
