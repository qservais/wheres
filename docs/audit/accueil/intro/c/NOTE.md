# Le grain colle la une : version à intégrer

**Durées** : quotidien 933 ms, contact 533. Première 2 000 ms, contact 1 600. Une vibration légère, au contact. Attente possible à 334 ms (première : 1 400). Toucher : 150 ms.

**Principe** : la vraie page est dessous et ne bouge jamais. La couche la cache avec des papiers opaques, puis les retire. La page masque son petit grain tant que la couche est là et le rend à la fin, ou dès le toucher.

## Plans, du bas vers le haut
1. La vraie page. 2. Papier Crema, plein écran, bord bas déchiré : il part vers le haut (583 à 850). 3. Sol Miel tramé : il part vers le bas (683 à 867). 4. Bandes WHERE'S et COFFEE?. 5. Éclats. 6. Grand grain. 7. Petit grain. 8. Feuille en deux encres, au cadre exact de la photo.

## Le raccord
Le grand grain monte derrière le bord bas de la feuille (600 à 717) dans la pose du petit. La feuille est au-dessus de lui : elle seule le coupe. À 733 le petit est sur la même trajectoire, au bord de la photo, à sa taille finale ; à 767 il est au sommet, à 867 il est calé. Au même moment le bord déchiré remonte et découvre la photo en couleurs. Petit grain dans la photo (la une) : c'est ce bord qui le découvre. Petit grain hors de la photo : il sort par le côté que coupe sa trajectoire, en haut au téléphone, à gauche à l'ordinateur.

## Calcul
Entrées : `largeur, hauteur, haut, photo {cx, cy, w, h, angle, bord, image}, grain {pose, x, y, taille}, geste`. `fond`, `bordCobalt` et `barre` ne servent plus : rien de la page n'est redessiné. `photo.bord` est l'épaisseur du cadre blanc (0 pour le timbre).
Une place est une somme : `{"S": 0.5, "cte": 3}` vaut 0,5 S + 3. `regles` se calcule dans l'ordre, avec un min ou un max. Une pose hérite de la précédente ; `null` retire la pièce. Une pose tient jusqu'à la suivante, sauf les pistes fluides (papier Crema, sol, envol des bandes, bord de la feuille).
Deux encres : gris étirés entre 2 et 98 %, courbe réglée pour 52 % d'encre, points à 45° tous les 3,7 pt. Un dessin au trait sur papier clair (moyenne au-dessus de 0,76) passe en négatif. Sans image : Cobalt à pois.

## Brancher sur le site
- `charger(base)` lit `poses.json` et `assets/logo.json` ; `creer(hote, donnees, { premiere, partition })` ; attendre `s.pret`, puis `s.dessiner(ms)` à chaque image. À `s.duree`, `s.retirer()`.
- Page pas prête à `s.tenue` : figer `ms` et passer `dessiner(s.tenue, attente)`. Dès qu'elle l'est, reprendre `ms`. Ne jamais attendre exprès.
- La vitesse suit l'horloge, pas le nombre d'images.
- Toucher, touche ou défilement : `const q = s.quitter()`, puis `q.dessiner(ms)` pendant 150 ms. Rendre les touchers à la page tout de suite.
- Réduire les animations, retour d'arrière-plan, changement de page, lien direct : ne pas créer la couche. Elle est `aria-hidden` et ne prend pas le focus.
- Images d'un autre domaine : il faut CORS, sinon la trame ne peut pas lire la photo.

## Ce que Swift fait autrement
- Un `Canvas` dans une `TimelineView(.animation)`, mêmes valeurs lues dans `poses.json`. Bandes, sol et feuille se rendent une fois en image, hors du fil principal.
- Première image : F5EDDA, comme l'écran de lancement. La barre d'état reste au système et ne bouge pas.
- `haut` est la zone sûre du haut. Le sol descend sous l'indicateur d'accueil.
- Vibration : générateur préparé à 467 ms, joué à 533 (1 600 la première fois).
- Bords déchirés : même suite pseudo-aléatoire (`hasard`, 32 bits non signés) pour le même papier.
- VoiceOver actif : pas d'intro, le premier élément lu est le titre de la page.

## Démonstration
`index.html?etat=une|dhab|pres|escale|carnet&taille=390|320|430|1280&lecture=1`, avec `premiere=1`, `attente=ms`, `toucher=ms` (à servir en http).
Les dessous sont de vraies captures. Le petit grain y est effacé ; pour la une et À deux pas, une vraie photo remplace l'illustration de repli.
