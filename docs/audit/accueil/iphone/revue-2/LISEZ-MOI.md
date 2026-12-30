# Accueil iPhone · deuxième dossier de revue (#219)

Réponse à la [revue du 30/12/2026](https://github.com/qservais/wheres/issues/219#issuecomment-8224263896) (8,2/10).

- **App** : commit `9cd47457`, compilée en Debug, version 1.0.0, build 1. Rien n'a été envoyé sur TestFlight.
- **Site comparé** : même code que `0f712a7d`, rendu dans WebKit.
- **Mêmes données des deux côtés** : `scripts/demo-accueil.ts --photos`, mardi 22/12/2026 à 11 h, heure de Bruxelles.
- Les membres, les visites, la sélection et les cafés de Namur, de Maastricht et de Port-Exemple sont inventés. Les cafés de Liège sont vrais, avec leurs vraies photos ; aucun ne porte une offre inventée.
- Le premier dossier est à côté, dans `../planches` et `../films`.

## Planches

Planche 09 (sauf « Dans ton carnet » et « Premier tampon ») et « La sélection » de la planche 08 : `9cd47457`. Les autres datent de `73eb0da7` à `3600afdd`. Une seule différence visible depuis : le lien sous « Côté Hors-Château » nomme maintenant le café. L'espace entre un nom long et « Voir le café » a gagné 4 points.

| Planche | Contenu |
|---|---|
| `01-avant-apres-p1` | Panne sur petit iPhone, après un tampon, suggestion : avant, puis après. Les données ont changé entre les deux, la comparaison porte sur la mise en page. |
| `02-paires-invite-et-nouveau` | Site et app : invité ; nouveau membre en haut de page sur le site, sur « Ton premier tampon » dans l'app |
| `03-paires-trois-envies` | Site et app : « Comme d'hab ? », « Un peu différent », « Surprends-moi » |
| `04-paires-carnet-deux-pas-hors-ligne` | Site et app : « Dans ton carnet », « À deux pas » avec un bon inventé dans un café inventé ; hors ligne dans l'app |
| `05-paires-escales` | Site et app : première arrivée à Namur, à Maastricht et à Port-Exemple (ville fictive, autre fuseau) |
| `06-paires-villes-et-selection` | Site et app : la une de Maastricht et de Port-Exemple, la sélection ouverte (12 adresses) |
| `07-petit-iphone` | Huit états sur iPhone SE, 375 x 667 points |
| `08-grand-iphone` | Sept états sur iPhone 18 Pro Max |
| `09-tres-grand-texte` | Huit états avec la plus grande taille de texte d'iOS, dont le bas de la page |

## Films

Vrai rendu du simulateur, dans `films/`, au moins 440 pixels de large. Les gestes sont déclenchés par des arguments de lancement. Certains commencent par une ou deux secondes de la une d'un invité, le temps que le compte de démonstration soit lu.

| Film | Contenu | App |
|---|---|---|
| `01-premier-tampon` | « Tamponner sur place », visite confirmée, stickers, puis « Dans ton carnet » en haut de page. À l'heure réelle, d'où « Fermé ». | `e72cd527` |
| `02-invite-tamponner` | Un invité touche « Tamponner sur place » : « Connecte-toi pour tamponner », le café gardé ; la croix ne couvre plus le titre | `9974c463` |
| `03-envies` | Comme d'hab, un peu différent, surprends-moi, et retour : le même geste dans les deux sens | `3600afdd` |
| `04-masquer-retrouver` | Masquer pour aujourd'hui, puis « La revoir » : un seul bord monte jusqu'à l'heure | `3600afdd` |
| `05-a-deux-pas` | « Autour de moi » à Namur, café et bon inventés | `9cd47457` |
| `06-changer-de-ville` | De Liège à Port-Exemple par « Mes villes », ville fictive à l'heure de New York : 5 h du matin, donc fermé | `9cd47457` |
| `07-selection-et-retour` | La sélection s'ouvre, le retour rend la même place | `73eb0da7` |
| `08-coupure-et-retour` | Le réseau part, le bandeau pousse la page ; le réseau revient, il repart avec ses mots | `e72cd527` |
| `09-barre-et-grain` | La barre se replie, le grain s'écarte, puis se rouvre | `9cd47457` |
| `10-petit-iphone-defilement` | Toute la page sur iPhone SE | `9974c463` |
| `11-tres-grand-texte` | Toute la page avec la plus grande taille de texte | `9cd47457` |
| `12-mouvement-reduit` | Envies, masquer, retrouver, coupure et retour, « Réduire les animations » actif : tout change d'un coup | `73eb0da7` |

## Défauts trouvés en filmant, corrigés

- **Toute la une du jour était perdue sans sélection écrite à la main.** Le site compose alors une sélection sans identifiant ; l'app en exigeait un, rejetait la page entière et affichait « Le service ne répond pas ». Les données de démonstration de Liège ont une sélection à la main, ce qui le cachait. Test ajouté.
- **Après un tampon posé depuis l'Accueil, on retombait en bas de page**, la récompense hors de l'écran. La page revient maintenant sur « Dans ton carnet ».
- **Au retour du réseau, un autre message passait un instant** (« Le service ne répond pas ») et la photo recouvrait le titre. Le bandeau garde ses mots, la page bouge d'une seule pièce (avant iOS 17, un léger décalage peut rester).
- **La croix de l'écran de connexion couvrait le titre** au défilement.

## Suivi des remarques

| Remarque | Statut | Ce qui a changé dans l'app | Preuve |
|---|---|---|---|
| **P1-1** Barre et grain | Corrigé | La photo se réduit d'abord pour garder les commandes entières au-dessus de la barre. Si la place manque, la ligne passe entièrement dessous. Le grain replié s'écarte au plus court quand une commande arrive sous lui et ne revient pas en arrière. La position est revérifiée une fois la page posée. | Planches 01, 07, 08, films 09, 10 |
| **P1-2** Premier tampon | Corrigé | « Tamponner sur place » ouvre le même parcours que le bouton central. « Ouvrir mon passeport » (« Découvrir le passeport » pour un invité) passe en second. | Planches 02, 07, films 01, 02 |
| **P1-3** Après une visite | Corrigé | Aucun objectif ni panneau de progression pendant deux heures, sauf un bon. Vérifié à +119 min (carnet) et +120 min (magazine). | Planches 01, 04, film 01 |
| **P1-4** Contraste sur rose | Corrigé | Petits textes et liens dans l'encre `#183893` (5,39:1), grands titres toujours cobalt. | Code et premier dossier pour l'avant |
| **P1-5** Café proposé | Corrigé | « Voir le café » est l'action principale, les deux autres envies ont le même poids. « Voir le café » est à droite du nom ; « Masquer pour aujourd'hui » et « Régler les suggestions » sont sous « Autour de moi » et « Explorer », sans roue dentée. | Planches 01, 03, films 03, 04 |
| Adresse répétée, sélection | Corrigé | L'app n'avait pas d'écran pour une sélection de la rédaction : le lien menait à une page absente. Écran ajouté, même liste et même ordre que le site. | Planche 06 |
| À deux pas | Corrigé | Bon, horaire et position revérifiés tant que la suggestion est à l'écran. « tout près » sous 20 m. | Planche 04, tests |
| Autre fuseau | Corrigé | Ouverture, jour et fin de sélection dans le fuseau de la ville, téléphone à Bruxelles. | Planches 05, 06, tests |
| Mouvement réduit | Gardé | Bandeau, changement d'idée, masquer et retrouver changent d'un coup, sans animation. | Film 12 |
| Recadrage des photos, bureau, Explorer, gestion | Côté site | Voir le dossier du site. | |

## Relectures indépendantes, par des agents qui n'avaient pas écrit le code

- **Visuelle** : 8,7/10, aucun blocage. Six points corrigés. Non repris : l'ordre du titre avec un bon, trois points à la place de la roue dentée, le mot « carnet » (maquette validée), l'alignement de « Cafés Ubuntu », la ligne pointillée.
- **Visuelle, deuxième, sur ces planches et ces films** : 7,5/10, aucun blocage, neuf points gênants. L'objectif de 9 n'est pas atteint selon cette relecture. Suite donnée, sans nouvelle note depuis :
  - Corrigés : passage crema vers cobalt d'un seul bord, heure qui ne blanchit qu'une fois le cobalt arrivé ; « Voir le café » entier en très grand texte ; « établissement » plus coupé ; initiale gardée d'un écran à l'autre ; café nommé sous le quartier.
  - En partie : à l'ouverture, un habitué voit encore la une du magazine une à trois secondes, puis la sienne. L'app ne garde pas ses habitudes sur le téléphone, elle attend le site.
  - Laissés, à décider : trait foncé des dessins sur cobalt ; page de sélection plus simple que sur le site ; deux écrans qui s'enchaînent quand un invité tamponne.
  - Détails non repris : pointillé isolé au-dessus de « Masquer pour aujourd'hui », barre rouverte au retour d'une sélection, bas du cadre « À deux pas », point en fin de ligne à Port-Exemple, taille du timbre de Namur.
- **Code, première** : onze points, corrigés.
- **Code, deuxième** : neuf points, corrigés dans `5e2af247`. Les plus gênants : une sélection en cours annoncée disparue quand une vieille copie sortait d'abord, une liste vide sans explication au changement de ville, « à tout près » lu par VoiceOver sur la fiche. Une sélection finie mène à son thème si l'app le connaît, sinon vers le guide de la ville. Corrigés dans le code et compilés, pas rejoués un par un à l'écran.

## Tests

26 suites Swift sur 26 à `9cd47457`.

## Écarts qui restent entre le site et l'app

- « Voir mes bons » est un lien dans la phrase sur le site, un bouton dans l'app : la phrase y est déjà dans le bouton du café, et un bouton dans un bouton n'est pas lisible par VoiceOver.
- La barre du bas : Accueil, Carte, Passeport, Boutique dans l'app ; Explorer, Carte, Passeport, Moi sur le site.
- La photo des envies peut s'aplatir jusqu'à 2,5 pour 1 dans l'app sur petit écran (2,2 sinon), pour garder les deux autres envies au-dessus de la barre. Sur petit iPhone hors ligne, elles passent quand même dessous, en entier.
- Page de la sélection : numéros, cœurs et textes sur le site ; liste courte dans l'app.
- Tant que l'Accueil n'a pas été lu, l'app montre l'initiale donnée par le compte, qui peut différer de celle du prénom affiché. À aligner côté serveur.
- Une action refusée hors ligne garde dans l'app son message court au-dessus de la barre.

## Non vérifié

- **Un vrai iPhone** : fluidité, VoiceOver à l'oreille, mode avion.
- **De vrais touchers** : dans le simulateur, les gestes sont déclenchés par des arguments de lancement. La zone sous le doigt n'est pas prouvée.
- Le dernier code (`9cd47457`) n'a pas été relu par un autre agent.
- iOS 16 et le paysage.
- Le réglage permanent des suggestions et la sélection mise en avant par la rédaction n'ont pas été rejoués à l'écran.
