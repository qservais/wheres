# Introduction actuelle de l'app, avant refonte (#219)

`invite.mp4` et `habitue.mp4` : lancement à froid dans le simulateur (iPhone 390 × 844), app Debug, données de démonstration, 888 px de large. `simctl` n'enregistre une image que lorsque l'écran change : 26 images par seconde en moyenne, pas 60.

| Depuis l'ouverture de l'icône | Invité | Habitué |
|---|---|---|
| Première image de l'app | 3,5 s | 2,3 s |
| L'introduction part | 4,4 s | 3,1 s |
| Accueil entier à l'écran | 4,7 s | 3,4 s |

Lecture image par image, à 0,1 s près, un seul lancement de chaque. Sur un Mac de 8 Go et en Debug, ces durées ne valent pas pour un vrai iPhone ; celle de l'introduction (environ 1 s) est fixée par le code.

**Écran noir avant la première image : cause trouvée, corrigé après ces films.** Deux causes, chacune suffisante :

1. Notre projet : `LaunchScreen.storyboard` affichait `Splash`, un aplat Crema de 2732 × 2732. iOS l'estime à 29,9 Mo une fois ouvert, refuse au-delà de 25 Mo, et montre du noir. L'écran de lancement est maintenant une simple couleur, la même.
2. Notre façon de tester : `controle-ios.sh` compile sans signature, et iOS refuse aussi de lire l'écran de lancement d'une app non signée. Pour le voir dans le simulateur, signer une copie avant de l'installer : `codesign -f --deep -s - App.app`.

Après un premier refus, le simulateur n'essaie plus : ni relance, ni mise à jour, ni redémarrage, ni réinstallation n'y changent rien. Il faut un simulateur neuf ou effacé.

| Essai (iOS 27.3, simulateur neuf) | Résultat |
|---|---|
| App vide signée, ancien écran de lancement | Noir, « Estimated size (29900800) is over limit (25000000) » |
| App vide signée, écran de lancement par défaut | Blanc, image fabriquée |
| App vide signée, nouvel écran | Crema |
| Notre app signée, ancien écran | Noir, même erreur de taille |
| Notre app non signée, nouvel écran | Noir, erreur de signature |
| Notre app signée, nouvel écran | Crema de l'icône à l'introduction, deux lancements sur deux |

Pas vérifié sur un vrai iPhone. Une app installée y est toujours signée : seule la première cause peut s'y produire.
