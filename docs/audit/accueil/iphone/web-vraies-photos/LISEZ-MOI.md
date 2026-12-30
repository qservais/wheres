# Site de l'Accueil avec les vraies photos (#219)

Site au commit `4d067934`, données de `scripts/demo-accueil.ts --photos`, mardi 22/12/2026 à 11 h. Cafés de Liège vrais, avec leurs photos ; membres, visites, sélection, Namur et Port-Exemple inventés.

- `chrome/` : 320, 375, 390, 768 et 1280 px, six états. `-long` : la page entière, sans la barre.
- `safari/` : 390 et 1280 px dans WebKit, neuf états.
- `films/` : WebKit, en WebM, avec les secondes de chargement au début.

## Recadrages regardés

| Photo | Constat |
|---|---|
| Façade du Coffee Club (sujet haut) | **Le haut de « COFFEE » est coupé à toutes les largeurs.** Net à 320, 375 et 390 ; à 1280, le ruban couvre aussi le « C ». |
| Baliô, gobelet à gauche | Entier dès 768 px, le bas du gobelet coupé sur téléphone. La bouteille est coupée en haut, le sujet reste lisible. |
| Corta, part de gâteau | Entière partout, le verre touche le bord haut sur téléphone. |
| Les cafés Meers, en une | L'assiette est entière partout. Le verre est coupé en haut à 320 seulement. |

À 320 et 375 px, de petites dents noires restent visibles au bord gauche de l'étiquette « Les cafés Meers ». Aucun défaut propre à Safari n'a été vu dans ces états.
