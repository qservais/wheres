# Guide de première ouverture (app)

Six écrans à la première ouverture ordinaire de l'app. Écran : `src/components/AppGuide.astro`. Décisions : `src/scripts/guide.ts`. Branchement au téléphone : `phoneForGuide()` dans `src/scripts/native.ts`. Textes : clés `guide.*` de `src/i18n/`.

## Règles
- **Quand** : accueil nu, invité, app jamais utilisée. Jamais par-dessus un lien entrant, un raccourci, une notification ou un retour de connexion : le guide attend l'ouverture ordinaire suivante. Une présentation par lancement.
- **Anciens utilisateurs** (membre connecté, ou n'importe quel réglage `wc:app:*` déjà posé) : seulement « Revoir le guide de départ », dans Moi et Paramètres. Rejouer n'enregistre rien.
- **Mémoire** : `wc:app:guide` = version, étape, `end` (`fini` ou `passe`). Séparée des autorisations et des alertes.
- **Autorisations** : seulement sur un geste. Une réponse déjà donnée n'est jamais redemandée. « Alertes activées. » s'affiche si l'iPhone garde vraiment des cafés sous surveillance.
- **Étapes adaptées** : alertes si la coque a Nearby et que la position est accordée ; sinon, sans Nearby (Android), rappel du week-end s'il est disponible et éteint ; sinon rien.
- **Éteindre** : `GUIDE = false` dans `src/lib/features.ts`, puis déployer. Les choix de chacun restent.

## Web ou build natif
Tout est côté site : un déploiement suffit pour les apps déjà installées. Aucun fichier natif ne change. « Ouvrir les réglages » n'est pas proposé : aucun plugin installé ne le fait, le texte dit où aller. L'ajouter demanderait un nouveau build.

## Règle d'Apple
Un écran maison placé avant une demande d'autorisation y mène toujours ([Human Interface Guidelines, Privacy](https://developer.apple.com/design/human-interface-guidelines/privacy)). Décision de Quentin, 24/12/2026 :
- Position et alertes : un seul bouton, « Continuer », qui ouvre la demande. Ni « Passer », ni « Plus tard ». « Retour » reste : il ne permet pas de contourner la demande.
- Refus : le guide avance, sans message ni seconde demande.
- « Passer » reste sur les autres écrans. « Plus tard » ne reste que si aucune demande ne suit : notifications déjà permises, rappel du week-end sur Android.
- Position « pendant l'utilisation » seulement : l'app ne demande jamais la position permanente.
- Sans réponse du téléphone en 30 secondes, le guide avance quand même.

## Recette, 24/12/2026
Simulé = plugins natifs simulés dans Playwright (`tests/e2e/guide.spec.ts`), Chromium, plus captures WebKit. Aucun appareil physique, aucun simulateur iOS ou Android n'a servi.

| Cas | Résultat |
|---|---|
| iPhone neuf, invité, deux accords : une demande par étape, Explorer sans compte | Simulé, réussi |
| iPhone réel : entrée dans une zone, puis toucher vers la bonne fiche | **Non testé** |
| Refus de la position : la suite s'enchaîne, rien n'est redemandé | Simulé, réussi |
| Refus des notifications : on arrive au bout, rien n'est programmé | Simulé, réussi |
| Un seul bouton sur les deux écrans de demande | Simulé, réussi |
| Téléphone qui ne répond jamais, position approximative | Simulé, réussi |
| Services de localisation coupés pour tout l'iPhone | **Non testé** (traité comme un refus) |
| Autorisations changées dans Réglages puis retour, réseau coupé, aucun café | Simulé, réussi |
| Android sans Nearby : rappel, bouton retour | Simulé, réussi |
| Android : refus du rappel | Simulé, réussi |
| Android avec Nearby | Sans objet : ce plugin n'existe pas sur Android |
| Passer, redémarrer, reprendre, rejouer, double appui, compte existant, lien profond | Simulé, réussi |
| Changement de compte | **Non testé** (le guide n'est jamais présenté à un membre) |
| Navigateur : aucune demande du guide | Simulé avec l'User-Agent de Safari, réussi. Navigateur Android : **non testé** |
| 320 et 390 px, texte à 135 %, mouvement réduit | Réussi |
| VoiceOver, TalkBack | **Non testé** (titre focalisé à chaque étape, réponses annoncées par `role="status"`) |
| Aucune visite, récompense ou offre écrite | Vérifié : aucune requête autre que GET pendant le parcours |
| Aucune coordonnée journalisée | Vérifié dans le code : la position reste sur l'appareil |
