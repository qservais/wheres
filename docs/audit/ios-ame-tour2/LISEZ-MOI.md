# Where's Coffee? sur iPhone · dossier de revue, tour 2

Ce dossier répond à la [revue artistique indépendante](https://github.com/qservais/wheres/issues/219#issuecomment-8182762108) (7,6/10). Tout vient du simulateur iPhone 17 (402 x 874), avec des membres, offres, avis et classements inventés sur de vrais cafés.

- **Code :** PR [#256](https://github.com/qservais/wheres/pull/256), branche `feat/ios-ame`, commit `43b6810`.
- **Captures :** toutes refaites au commit `43b6810` (écrans, petit iPhone, très grand texte, raccourcis, iMessage). Widgets, Dynamic Island et Coffee Tour : commit `4ba5404`, inchangés depuis. Écran verrouillé : commit `943dc75`.
- **Build :** Debug, Xcode 27.3, version 1.0.0 (1), compilé sur Mac sans GitHub Actions. Aucun build TestFlight de cette refonte.
- **Tests :** 24 groupes Swift réussis, vitest 1162/1162, `astro check` sans erreur.

## Où trouver quoi

| Dossier | Contenu |
|---|---|
| `planches/` | Toutes les surfaces, par sujet, numérotées comme au tour 1 pour comparer |
| `avant-apres/` | Tour 1 (jugé par la revue) à gauche, tour 2 à droite, mêmes cadrages |
| `barre/` | La barre B retenue par Quentin : chaque onglet, trois formats, le grain. La comparaison A, B, C du tour précédent est dans `barre/comparaison/` |
| `videos/` | Les animations et les parcours, en continu |
| `MATRICE.md` | Chaque remarque de la revue, son statut, ce qui a changé, la preuve |
| `MOUVEMENT.md` | Chaque animation examinée : avant, après, repli « Réduire les animations » |

## Les planches

| N° | Sujet | Remarques de la revue concernées |
|---|---|---|
| 01, 02 | Accueil membre, invité, nouveau membre | 01, 11 |
| 03 | Catalogue et listes | 02 |
| 04, 05 | Fiche café | 03, 04 |
| 06 | Barre, grain, carte | 04, 05 |
| 07, 08 | Passeport et ses états | 06 |
| 09 | Ma planche, détail d'un sticker | 07, 20 |
| 10 | Tampon et ticket | 08 |
| 11 | Journal, mois, année, document | (préservés) |
| 12 | Boutique, échange, bons | 09 |
| 13, 14 | Moi et sous-pages | 10 |
| 15 | Invité | 11 |
| 16 | Hors ligne et service muet | 12 |
| 17 | Très grand texte (AX5) | 13 |
| 18 | Petit iPhone (375 x 667) | 14 |
| 19, 20 | Widgets : clair, sombre, teinté, transparent, états | 15 |
| 21 | Écran verrouillé, Dynamic Island, Coffee Tour | 16, 17, 18 |
| 22 | iMessage, notifications, raccourcis de l'icône, PNG transparent | 19, 20 |

## Ce qui a été réellement testé

- Compilation des trois cibles et tests sur Mac.
- Chaque écran photographié après correction, en taille normale ; les écrans clés à 375 x 667 et en très grand texte (AX5).
- Widgets posés sur un vrai écran d'accueil de simulateur, écran verrouillé, Dynamic Island, activité en direct, tiroir Messages.
- Feuille de partage d'iOS et enregistrement dans Photos, sur simulateur.

## Ce qui reste à vérifier sur un iPhone physique

- L'image reçue dans WhatsApp et dans Messenger, et sa transparence à l'arrivée.
- L'import d'un lot de stickers dans WhatsApp, puis la réutilisation d'un sticker. Sans WhatsApp sur le simulateur, seul l'état « WhatsApp absent » est prouvé.
- Les vibrations, la fluidité réelle des animations, VoiceOver à l'oreille.
- Le Coffee Tour « en pause » à l'échéance, que le simulateur ne redessine pas.
- Notifications reçues avec leur vignette.
- Un build signé : aucune distribution TestFlight n'est faite sans l'accord de Quentin.

## Décisions de Quentin (29 décembre)

1. **Barre B** : quatre libellés, pastille Cobalt autour du picto actif seul, tampon Miel au centre. A et C sont retirés du code.
2. **Bons** : « Présenter » en contour quand plusieurs bons sont affichés, en Miel quand le bon est seul dans sa fiche.
3. **Photos** : le point focal décide toujours ; une photo debout ne descend que légèrement, sans couper une enseigne.
4. **Très grand texte** : bande de papier opaque derrière la navigation, qui reste dépliée.
5. **Accueil** : une seule mention par café à la une.

Une revue interne indépendante a aussi noté 59 surfaces sur les rendus compilés (moyenne 7,8) ; ses 74 défauts sont corrigés ou refusés avec leur raison.

## Les vidéos

| Fichier | Ce qu'on y voit |
|---|---|
| `videos/1-tampon-ticket.mp4` | De la fiche au tampon : « Ma visite », l'enregistrement, l'encre qui claque, le sticker gagné |
| `videos/2-barre-grain.mp4` | L'Accueil qui défile, la barre qui se replie en grain et revient, le passage à la Carte |
| `videos/3-photo-fiche.mp4` | De l'Accueil à la fiche, puis la galerie et le passage d'une photo à l'autre |
| `videos/4-passeport-livret.mp4` | Le Passeport : la page Ville, les tampons du mois, les quartiers, la semaine |
| `videos/5-planche-sticker.mp4` | Ma planche qui se peuple, puis un sticker qu'on ouvre |
| `videos/6-accueil-ouverture.mp4` | L'arrivée sur l'Accueil et le défilement jusqu'aux quartiers |
| `videos/7-bilans.mp4` | Mon mois, puis Mon année |
| `videos/8-carte.mp4` | La carte, puis un café choisi et son panneau |

**Les vidéos datent d'avant la barre B et la revue interne** (commit `246b9ff`) : elles montrent le mouvement, pas le dessin final de la barre. Simulateur sur un Mac de 8 Go, donc la cadence n'est pas celle d'un iPhone. La première s'arrête au sticker gagné ; le ticket posé est sur la planche 10. La transformation de la barre B en grain n'est pas refilmée : elle est en images dans `barre/b-grain.jpg`.

## Non prouvé dans ce dossier

- **Notifications :** les trois arrivent avec leurs textes, mais la vignette dessinée ne s'affiche pas sur le simulateur.
- **WhatsApp et Messenger :** absents du simulateur. Seul l'état « sans WhatsApp » est montré.
- **Mouvement de la barre B :** non refilmé.
- **Fluidité, vibrations, VoiceOver à l'oreille :** iPhone physique.
