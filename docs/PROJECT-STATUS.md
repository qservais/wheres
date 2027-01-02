# État du projet

Relevé le 02/01/2027. Ce fichier donne l'essentiel ; l'état à la minute vient de `node scripts/sync.mjs`. On le modifie quand un chantier, un problème ou une version change, pas à chaque PR.

## Versions

| Canal | État |
|---|---|
| Web | en ligne sur wheres.coffee, à jour avec `main` (`node scripts/sync.mjs` dit ce qui reste à déployer). Migrations appliquées jusqu'à 0023 |
| iPhone | 1.0.0, build 44 chez les testeurs (TestFlight) depuis le 02/01/2027, commit `c8c6420b` : grands vides retirés de la fiche et de l'Accueil, alertes vers des cafés ouverts (issue 271). Fiche App Store remplie avec le build 41, **pas soumise**. Réglée sur une sortie automatique : l'app paraît dès qu'Apple la valide |
| Android | compile et passe les tests automatiques. Pas publié : pas encore de compte Google Play |

## Chantiers

| Chantier | Référence | État |
|---|---|---|
| Accueil dynamique, site et iPhone | issue 219, PR 257 | site en ligne, build 44 en test. Reste : l'essai de Quentin sur son iPhone, puis son accord pour l'App Store |
| Gestion du guide en discutant | `docs/gestion.md` | lots 0 à 4 en service : fiches, photos, nouveaux cafés, offres, contrôle qualité, stickers et notifications. Reste : les limites des quartiers, à montrer sur une carte |
| Collaboration ChatGPT, Claude, Quentin | `docs/DESIGN-HANDOFF.md`, branche `audit/captures` | en service depuis le 02/01/2027 : échanges dans l'issue du chantier |
| King du comptoir | PR 85 | prêt, éteint, attend la validation des règles. En conflit avec `main` |
| Une seule échelle de texte | PR 89 | prêt, attend l'avis sur les captures |
| Envoi iPhone depuis le Mac | PR 80 | fusionné. TestFlight part sans demander depuis le 02/01/2027 |
| Coupon Apple Wallet par bon | `docs/research/2026-12-25-etude-apple-wallet.md` | étude rendue (issue 124). Rien de développé : attend les décisions de Quentin, après les échéances par bon (issue 122) |

### Après la publication de l'Accueil

- Le petit grain qui sort par-dessus le bord de la photo (dessin du tour 4, pas intégré).
- Un outil de tampon rond, comme son empreinte.
- iPhone, liste des cafés impossible à charger : l'Accueil écrit « LIEGE » sans accent.
- iPhone, grand texte à 375 points : un quartier sur deux lignes touche le nom du café.
- iPhone, un bon qui arrive plusieurs secondes après l'ouverture d'une fiche à 375 points : les onglets disparaissent d'une image à l'autre (PR 276). Garder la position de lecture si la personne a déjà défilé.
- Supprimer un compte créé avec Apple : révoquer l'accès tout seul. Aujourd'hui, l'app explique comment le retirer dans les réglages de l'iPhone.
- Avant d'ouvrir une ville dans un autre fuseau : séries, quêtes, classement, bons et une partie des stickers sont encore à l'heure de Bruxelles.

## Problèmes connus

- **App Store** : avant de soumettre, vérifier dans App Store Connect le questionnaire de confidentialité (`mobile/store/confidentialite.md`) et le statut de commerçant, et essayer la connexion du compte de démonstration.
- **Introduction** : elle ne joue pas toujours à la première visite sur téléphone (2 visites neuves sur 4 au contrôle du 01/01/2027). C'est prévu quand la photo n'est pas prête ; la cause n'a pas été mesurée.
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
