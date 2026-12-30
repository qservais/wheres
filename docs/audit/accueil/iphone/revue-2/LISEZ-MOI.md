# Accueil iPhone · deuxième dossier de revue (#219)

Réponse à la [revue du 30/12/2026](https://github.com/qservais/wheres/issues/219#issuecomment-8224263896) (8,2/10).

- **App** : commit `1a87fbcd`, compilée en Debug, version 1.0.0, build 1. Les planches datent de `5e2af247`, avant les deux corrections trouvées en filmant (plus bas). Rien n'a été envoyé sur TestFlight.
- **Site comparé** : même code que `ebc2b4c1`, rendu dans WebKit.
- **Mêmes données des deux côtés** : `scripts/demo-accueil.ts --photos`, mardi 22/12/2026 à 11 h, heure de Bruxelles.
- Les membres, les visites, la sélection et les cafés de Namur, de Maastricht et de Port-Exemple sont inventés. Les cafés de Liège sont vrais, avec leurs vraies photos ; aucun ne porte une offre inventée.
- Le premier dossier est à côté, dans `../planches` et `../films`.

## Planches

| Planche | Contenu |
|---|---|
| `01-avant-apres-p1` | Panne sur petit iPhone, après un tampon, suggestion : avant, puis après. Les données ont changé entre les deux, la comparaison porte sur la mise en page. |
| `02-paires-invite-et-nouveau` | Site et app : invité, nouveau membre, « Ton premier tampon » |
| `03-paires-trois-envies` | Site et app : « Comme d'hab ? », « Un peu différent », « Surprends-moi » |
| `04-paires-carnet-deux-pas-hors-ligne` | Site et app : « Dans ton carnet », « À deux pas » avec un bon inventé dans un café inventé ; hors ligne dans l'app |
| `05-paires-escales` | Site et app : première arrivée à Namur, à Maastricht et à Port-Exemple (ville fictive, autre fuseau) |
| `06-paires-villes-et-selection` | Site et app : la une de Maastricht et de Port-Exemple, la sélection ouverte (12 adresses) |
| `07-petit-iphone` | Huit états à 375 x 667 points |
| `08-grand-iphone` | Sept états sur iPhone 18 Pro Max |
| `09-tres-grand-texte` | Six états avec la plus grande taille de texte d'iOS |

## Films

Vrai rendu du simulateur, dans `films/`. Les gestes sont déclenchés par des arguments de lancement. Plusieurs commencent par une ou deux secondes de l'ancienne une, le temps que le compte de démonstration soit lu.

| Film | Contenu | App |
|---|---|---|
| `01-premier-tampon` | « Tamponner sur place », visite confirmée, stickers, puis « Dans ton carnet » en haut de page. À l'heure réelle, d'où « Fermé ». | `1a87fbcd` |
| `02-invite-tamponner` | Un invité touche « Tamponner sur place » : « Connecte-toi pour tamponner », le café gardé | `1a87fbcd` |
| `03-envies` | Comme d'hab, un peu différent, surprends-moi, et retour | `5e2af247` |
| `04-masquer-retrouver` | Masquer pour aujourd'hui, puis « La revoir » | `5e2af247` |
| `05-a-deux-pas` | « Autour de moi » à Namur, café et bon inventés | `1a87fbcd` |
| `06-changer-de-ville` | De Liège à Port-Exemple, ville fictive à l'heure de New York : 5 h du matin, donc fermé | `1a87fbcd` |
| `07-selection-et-retour` | La sélection s'ouvre, le retour rend la même place | `5e2af247` |
| `08-coupure-et-retour` | Le réseau part, le bandeau arrive ; le réseau revient | `5e2af247` |
| `09-barre-et-grain` | La barre se replie, le grain s'écarte, puis se rouvre | `5e2af247` |
| `10-petit-iphone-defilement` | Toute la page à 375 x 667 points | `1a87fbcd` |

## Deux défauts trouvés en filmant, corrigés dans `1a87fbcd`

- **Toute la une du jour était perdue sans sélection écrite à la main.** Le site compose alors une sélection sans identifiant ; l'app en exigeait un, rejetait la page entière et affichait « Le service ne répond pas ». Les données de démonstration de Liège ont une sélection à la main, ce qui le cachait. Test ajouté.
- **Après un tampon posé depuis l'Accueil, on retombait en bas de page**, la récompense hors de l'écran. La page revient maintenant sur « Dans ton carnet ».

## Suivi des remarques

| Remarque | Statut | Ce qui a changé dans l'app | Preuve |
|---|---|---|---|
| **P1-1** Barre et grain | Corrigé | La photo se réduit d'abord pour garder les commandes entières au-dessus de la barre. Si la place manque, la ligne passe entièrement dessous. Le grain replié s'écarte au plus court quand une commande arrive sous lui et ne revient pas en arrière. | Planches 01, 07, 08, films 09, 10 |
| **P1-2** Premier tampon | Corrigé | « Tamponner sur place » ouvre le même parcours que le bouton central. « Ouvrir mon passeport » (« Découvrir le passeport » pour un invité) passe en second. | Planches 02, 07, films 01, 02 |
| **P1-3** Après une visite | Corrigé | Aucun objectif ni panneau de progression pendant deux heures, sauf un bon. Vérifié à +119 min (carnet) et +120 min (magazine). | Planches 01, 04, film 01 |
| **P1-4** Contraste sur rose | Corrigé | Petits textes et liens dans l'encre `#183893` (5,39:1), grands titres toujours cobalt. | Code et premier dossier pour l'avant |
| **P1-5** Café proposé | Corrigé | « Voir le café » est l'action principale, les deux autres envies ont le même poids. Un menu permet de masquer pour aujourd'hui, de la revoir, ou de régler les suggestions. | Planches 01, 03, films 03, 04 |
| Adresse répétée, sélection | Corrigé | L'app n'avait pas d'écran pour une sélection de la rédaction : le lien menait à une page absente. Écran ajouté, même liste et même ordre que le site. | Planche 06 |
| À deux pas | Corrigé | Bon, horaire et position revérifiés tant que la suggestion est à l'écran. « tout près » sous 20 m. | Planche 04, tests |
| Autre fuseau | Corrigé | Ouverture, jour et fin de sélection dans le fuseau de la ville, téléphone à Bruxelles. | Planches 05, 06, tests |
| Mouvement réduit | Gardé | Bandeau, changement d'idée et retour en haut le respectent dans le code. Pas refilmé dans ce lot. | Premier dossier |
| Recadrage des photos, bureau, Explorer, gestion | Côté site | Voir le dossier du site. | |

## Relectures indépendantes, par des agents qui n'avaient pas écrit le code

- **Visuelle** : 8,7/10, aucun blocage. Six points corrigés. Non repris : l'ordre du titre avec un bon, trois points à la place de la roue dentée, le mot « carnet » (maquette validée), l'alignement de « Cafés Ubuntu », la ligne pointillée.
- **Code, première** : onze points, corrigés.
- **Code, deuxième** : neuf points, corrigés dans `5e2af247`. Les plus gênants : une sélection en cours annoncée disparue quand une vieille copie sortait d'abord, une liste vide sans explication au changement de ville, « à tout près » lu par VoiceOver sur la fiche. Une sélection finie mène à son thème si l'app le connaît, sinon vers le guide de la ville. Corrigés dans le code et compilés, pas rejoués un par un à l'écran.

## Tests

26 suites Swift sur 26 avec la correction de la sélection. Le retour en haut après un tampon, ajouté ensuite, est compilé et filmé (film 01).

## Écarts qui restent entre le site et l'app

- La photo des envies peut s'aplatir jusqu'à 2,4 pour 1 dans l'app (1,95 sur le site), seulement sur petit écran ou avec le bandeau hors ligne, pour garder les deux autres envies au-dessus de la barre. Sur petit iPhone hors ligne, elles passent quand même dessous.
- « Voir le café » est sous le nom dans l'app, à côté sur le site.
- « Explorer » seul quand le nom de la ville ne tient pas ; le site le met sur deux lignes.
- L'escale écrit « Ouvert » ; le site ajoute « jusqu'à 18 h ».
- Avec un bon : « Un bon t'y attend. » dans l'app, « Tu as un bon à y utiliser. » sur le site.
- « 10 h 36 » dans l'app, « 10:36 » sur le site, qui écrit aussi « 1 sur 37 cafés visités » au pluriel.
- L'initiale du profil, et la casquette que le site montre à certains membres là où l'app montre une initiale.
- Une action refusée hors ligne garde dans l'app son message court au-dessus de la barre.

## Non vérifié

- **Un vrai iPhone** : fluidité, VoiceOver à l'oreille, mode avion.
- **De vrais touchers** : dans le simulateur, les gestes sont déclenchés par des arguments de lancement. La zone sous le doigt n'est pas prouvée.
- iOS 16 et le paysage.
- Le réglage permanent des suggestions et la sélection mise en avant par la rédaction n'ont pas été rejoués à l'écran.
