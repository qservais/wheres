# Introduction actuelle de l'app, avant refonte (#219)

`invite.mp4` et `habitue.mp4` : lancement à froid dans le simulateur (iPhone 390 × 844), app Debug, données de démonstration, 888 px de large. `simctl` n'enregistre une image que lorsque l'écran change : 26 images par seconde en moyenne, pas 60.

| Depuis l'ouverture de l'icône | Invité | Habitué |
|---|---|---|
| Première image de l'app | 3,5 s | 2,3 s |
| L'introduction part | 4,4 s | 3,1 s |
| Accueil entier à l'écran | 4,7 s | 3,4 s |

Lecture image par image, à 0,1 s près, un seul lancement de chaque. Sur un Mac de 8 Go et en Debug, ces durées ne valent pas pour un vrai iPhone ; celle de l'introduction (environ 1 s) est fixée par le code.

**Écran noir avant la première image.** L'écran de lancement Crema n'apparaît pas dans le simulateur, sur deux tailles d'iPhone. Le journal d'iOS dit que l'image de lancement de l'app est refusée (« denylisted »). La cause n'est pas établie, et rien ne dit si un vrai iPhone est touché : à vérifier avec la nouvelle introduction.
