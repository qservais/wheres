# Accueil iPhone · deuxième dossier de revue (#219)

Réponse à la [revue du 30/12/2026](https://github.com/qservais/wheres/issues/219#issuecomment-8224263896) (8,2/10).

- **App** : commit `174845ff`, compilée en Debug, version 1.0.0, build 1. Rien n'a été envoyé sur TestFlight.
- **Site comparé** : commit `0a5f19e`, rendu dans WebKit.
- **Mêmes données des deux côtés** : `scripts/demo-accueil.ts --photos`, mardi 22/12/2026 à 11 h, heure de Bruxelles.
- Les membres, les visites, la sélection et les cafés de Namur, de Maastricht et de Port-Exemple sont inventés. Les cafés de Liège sont vrais, avec leurs vraies photos ; aucun ne porte une offre inventée.
- Le premier dossier est à côté, dans `../planches` et `../films`.

## Planches

Toutes refaites le 31/12/2026 aux deux commits ci-dessus. Dans la planche 01, « Avant » vient du premier dossier.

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
| `10-explorer-depuis-accueil` | « Explorer Liège » touché depuis l'Accueil. Le site rappelle l'idée du jour (« Retrouver mon idée ») ; Explorer dans l'app ne la montre pas. |

## Films

Vrai rendu du simulateur, dans `films/`, au moins 440 pixels de large. Les gestes sont déclenchés par des arguments de lancement. Les treize films sont refaits au même commit, `174845ff`.

| Film | Contenu |
|---|---|
| `01-premier-tampon` | « Tamponner sur place », visite confirmée, stickers, puis « Dans ton carnet » en haut de page. À l'heure réelle, 1 h 36 du matin, d'où « Fermé ». |
| `02-invite-tamponner` | Un invité touche « Tamponner sur place » : « Connecte-toi pour tamponner », le café gardé ; un seul écran, sans la fiche dessous |
| `03-envies` | Comme d'hab, un peu différent, surprends-moi, et retour : le même geste dans les deux sens |
| `04-masquer-retrouver` | Masquer pour aujourd'hui, puis « La revoir » : un seul bord monte jusqu'à l'heure |
| `05-a-deux-pas` | « Autour de moi » à Namur, café et bon inventés |
| `06-changer-de-ville` | De Liège à Port-Exemple par « Mes villes », ville fictive à l'heure de New York : 5 h du matin, donc fermé |
| `07-selection-et-retour` | La sélection s'ouvre, le retour rend la même place |
| `08-coupure-et-retour` | Le réseau part, le bandeau pousse la page ; le réseau revient, il repart avec ses mots |
| `09-barre-et-grain` | La barre se replie, le grain s'écarte, puis se rouvre |
| `10-petit-iphone-defilement` | Toute la page sur iPhone SE |
| `11-tres-grand-texte` | Toute la page avec la plus grande taille de texte |
| `12-mouvement-reduit` | Envies, masquer, retrouver, coupure et retour, « Réduire les animations » actif : tout change d'un coup |
| `13-ouverture-habitue` | Lancement à froid d'un habitué : « Comme d'hab ? » dès que l'introduction se lève, sans passer par le magazine, et sans écran noir avant l'introduction (app signée). L'app avait déjà reconnu ce membre. |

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
  - Corrigés ensuite, avec les dix remarques de la relecture d'ensemble :
    - À l'ouverture, un habitué retrouve tout de suite sa une du jour. Elle est gardée sur l'iPhone, liée au compte, à la ville et au jour, sans position ni bon ; effacée à la déconnexion, au changement de compte et le lendemain. Sans copie gardée, la place attend 2,5 s au plus. Conserver cette suggestion sur le téléphone est un choix à confirmer par Quentin.
    - Un invité qui tamponne voit un seul écran, la connexion, café gardé.
    - Page de sélection : numéro, adresse et attributs, comme sur le site.
    - Graisses du site sur les liens, les boutons, les surtitres et la ligne d'horaire ; pas de point d'état sur la une du magazine.
    - Marge sous le trait de l'étiquette ; timbre de Namur à la taille du site ; bord perforé du visa ; plus de point en fin de ligne à Port-Exemple.
    - L'initiale de l'en-tête suit la règle du site.
    - Les dessins sur cobalt venaient d'un cache de la démonstration, pas de l'app.
    - Le logo de la une était écrasé en hauteur (720 × 88 au lieu de 720 × 120) : il garde ses proportions, seules ses marges vides sont rognées. Aucun autre dessin n'est forcé dans un rapport qui n'est pas le sien.
  - Assumés : pointillé au-dessus de « Masquer pour aujourd'hui » (il sépare le réglage du choix), barre rouverte au retour d'une sélection (la page reprend sa place, ses commandes aussi).
- **Code, première** : onze points, corrigés.
- **Code, troisième** (`9cd47457` et `90dd562d`) : aucun blocage, un point gênant et sept petits. Sept corrigés dans `c3ca4700`, dont un geste qui aurait pu partir avant que le compte soit reconnu. Assumé : après un tampon, la une gardée s'efface au bout de deux heures, avec « Dans ton carnet ». Les commits suivants (initiale, logo, rang) n'ont pas été relus.
- **Code, deuxième** : neuf points, corrigés dans `5e2af247`. Les plus gênants : une sélection en cours annoncée disparue quand une vieille copie sortait d'abord, une liste vide sans explication au changement de ville, « à tout près » lu par VoiceOver sur la fiche. Une sélection finie mène à son thème si l'app le connaît, sinon vers le guide de la ville. Corrigés dans le code et compilés, pas rejoués un par un à l'écran.

## Dix corrections après la relecture à 8,7/10

1. **Copie du jour sur l'iPhone.** Elle garde seulement `compte` (empreinte SHA-256), `fuseau` et `une` : `city`, `day`, `front`, `hidden`, `until`, `cover` (`cafe`, `angle`) ; pour « Comme d'hab ? » seulement, `firstName` et `suggestion` (`usual`, `different`, `surprise`, chacun avec `cafe` et `reason`). La phrase qui nommait une boisson est coupée. Après un tampon : `compte`, `fuseau` et `jour`, effacés le lendemain. Jamais : boisson, visite, heure, stickers, progression, bon, adresses proches.
2. **Café gardé** pendant 30 minutes, même si iOS ferme l'app pendant qu'on lit son code.
3. **Après la connexion**, un café fermé ou un compte pas encore reconnu ouvre la fiche et le dit.
4. **« Masquer » sans réseau** : l'app le dit et renvoie la demande au retour du réseau, jamais au nom d'un autre compte.
5. **Logo de la une** aligné sur les filets, sans déformation.
6. **Interlignes** : l'accent d'« INVENTÉ » et le trait rouge ne touchent plus la ligne voisine.
7. **« Premier tampon »** sans mot seul en fin de texte ; le pointillé suit la ligne « Masquer ».
8. **Heure** claire dès que le cobalt arrive dessous. Sur « À deux pas », elle change environ une image trop tôt.
9. **Hors ligne** : « Horaire enregistré : ouvert jusqu'à 18 h », « Horaire enregistré : fermé, rouvre demain à 8 h 30 ».
10. **Sélection** : « Les 12 adresses ».

Repris du site : étiquette de la une en deux lignes égales, « Escale à » plus petit que la ville, motif et horaire sur deux lignes, café « À deux pas » remplacé dans la sélection.

**Relecture du code par un agent neuf** (`582dd11e` à `b391ce62`) : aucun blocage, trois points (boisson dans la copie, trace du compte après un tampon, masquage perdu quand une autre une passe devant), corrigés dans `174845ff`. Ces trois corrections sont testées, pas relues.

## Tests

26 suites Swift sur 26 à `174845ff`, dont les champs exacts de la copie du jour et son effacement : déconnexion, autre compte, invité, lendemain, autre ville, fichier illisible.

## Écarts qui restent entre le site et l'app

- « Voir mes bons » est un lien dans la phrase sur le site, un bouton dans l'app : la phrase y est déjà dans le bouton du café, et un bouton dans un bouton n'est pas lisible par VoiceOver.
- **Reste visible** : sur « Comme d'hab ? » à 390 px et sur grand iPhone, deux petits bouts du pointillé dépassent de chaque côté de la barre du bas (planches 01, 03, 08).
- « À deux pas » dans l'app : la bande crème sous le dessin est le sol de l'illustration, plus visible car le cadre est plus haut que sur le site. Ce n'est pas une transition (planche 04).
- « Retrouver mon idée » dans Explorer existe sur le site, pas dans l'app (planche 10).
- La barre du bas : Accueil, Carte, Passeport, Boutique dans l'app ; Explorer, Carte, Passeport, Moi sur le site.
- La photo des envies peut s'aplatir jusqu'à 2,5 pour 1 dans l'app sur petit écran (2,2 sinon), pour garder les deux autres envies au-dessus de la barre. Sur petit iPhone hors ligne, elles passent quand même dessous, en entier.
- Page de la sélection : les cœurs et la phrase par café restent sur le site, l'app n'en reçoit pas les données.
- Une action refusée hors ligne garde dans l'app son message court au-dessus de la barre.

## Non vérifié

- **Un vrai iPhone** : fluidité, VoiceOver à l'oreille, mode avion.
- **De vrais touchers** : dans le simulateur, les gestes sont déclenchés par des arguments de lancement. La zone sous le doigt n'est pas prouvée.
- iOS 16 et le paysage.
- Les messages après la connexion (point 3) et le café gardé après une fermeture (point 2) : écrits et compilés, pas rejoués à l'écran.
- Au tout premier lancement après une installation, le simulateur a mis plus de dix secondes à reconnaître le membre : le magazine passe d'abord. Pas mesuré sur un vrai iPhone.
- Le réglage permanent des suggestions et la sélection mise en avant par la rédaction n'ont pas été rejoués à l'écran.
