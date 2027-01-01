# Site de l'Accueil avec les vraies photos (#219)

Site au commit `0a5f19e`, données de `scripts/demo-accueil.ts --photos`, mardi 22/12/2026 à 11 h. Cafés de Liège vrais, avec leurs photos ; membres, visites, sélection, Namur, Maastricht et Port-Exemple inventés. Aucune offre inventée chez un vrai café.

- `chrome/` (Chromium) et `safari/` (WebKit) : 390 et 1280 px, dix-sept états, dont les quatre escales. `-long` : la page entière à 390 px, sans la barre.
- `explorer-depuis-accueil` et `tres-grand-texte` : à 390 px seulement. À 1280 px, l'outil de capture ne reproduit pas le vrai réglage du navigateur.
- `films/` : WebKit, en WebM, pris à un état antérieur du site (`4d067934`), pas refaits.

## Dentelure des timbres dans WebKit

Namur, Maastricht, Port-Exemple, la petite escale de Liège et « Dans ton carnet », à 390 et 1280 px : les trous partent du bord sur les quatre côtés. Avant `0a5f19e`, ceux du bord droit de Namur étaient entiers et suivis d'une bande blanche.
