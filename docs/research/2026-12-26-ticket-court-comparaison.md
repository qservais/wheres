# Ticket de passage court, « Comme la dernière fois ? » : prototype et méthode de comparaison

Issue 151, plan B, phase 3/4. Prototype privé : `/fr/dev/ticket/`, servi par `npm run dev` seulement (404 en production). Rien n'est en ligne et rien n'a été montré à un membre.

## Ce que montre le prototype

- **Court** : le résultat, le gain, « Ranger le ticket », puis une seule suite facultative, la boisson. Avis, quête, question et objectif suivant ne sont plus sur le ticket : une phrase renvoie à la fiche et au journal, où ils existent déjà.
- **Rappel** : si ce compte a déjà renseigné une boisson à cette adresse, « La dernière fois, tu avais pris un espresso. Et aujourd'hui ? », avec « Un espresso » et « Autre boisson ». Rien n'est choisi d'avance. Sans boisson renseignée ici, une pastille « Noter ma boisson », sans suggestion.
- **Actuel** : `VisitTicket.astro` tel qu'il est en ligne, avec le même contenu fictif, montré figé.
- Cinq situations (premier passage, retour avec boisson, retour sans boisson, autre adresse de la même maison, autre compte) et trois résultats (tamponné, localisation refusée, trop loin).

## Règle du rappel (`src/lib/ticket-court.ts`)

La dernière boisson renseignée par le même membre, à la même adresse, avant ce passage. Un passage sans boisson est sauté. Une autre adresse de la même maison ou un autre compte ne suggère jamais rien. « Autre » ne nomme rien, donc pas de rappel.

## Mesures du prototype (Chromium, cas « retour avec boisson », tamponné)

| Écran | Texte | Hauteur court | Hauteur actuel | Bas de « Ranger » court | Bas de « Ranger » actuel |
|---|---|---|---|---|---|
| 320 × 568 | 100 % | 377 px | 670 px | 209 px | 653 px |
| 320 × 568 | 135 % | 589 px | 990 px | 283 px | 967 px |
| 390 × 844 | 100 % | 377 px | 626 px | 209 px | 609 px |
| 390 × 844 | 135 % | 528 px | 792 px | 248 px | 770 px |

Distances mesurées depuis le haut du ticket. Sur le ticket court, « Ranger le ticket » tient dans l'écran sans défiler dans tous les cas testés, y compris localisation refusée et trop loin.

## Choix à trancher avant toute mise en ligne

1. « Ranger le ticket » est placé juste sous le gain, avant la boisson. En bas du ticket, il sortait de l'écran à 320 px en texte agrandi.
2. La seule suite gardée est la boisson. Le bouton « Donner mon avis » et son gain de woffees quittent le ticket : l'avis reste possible sur la fiche, mais moins visible.
3. Les lignes de contexte (« Ton 3e passage ici », série, quête réussie) et le détail des gains ne sont pas repris.
4. Sans historique, les neuf pastilles sont repliées derrière « Noter ma boisson » : un geste de plus pour un premier passage.

## Limites

- Journal, adresses, comptes et gains inventés. Aucune écriture : sur le ticket court, chaque geste est un lien et l'état vit dans l'adresse de la page (le ticket actuel garde son formulaire de boisson, rendu inerte). Le double toucher et le retour arrière ne peuvent donc rien créer ici ; en vrai, la protection reste celle du serveur, à vérifier lors de l'intégration.
- La boisson rappelée viendrait de `visits.drink`, déjà privée. Le prototype ne l'affiche nulle part ailleurs ; aucun profil ni partage public n'est touché.
- Après un choix, la zone de la boisson ignore les touchers pendant une demi-seconde, pour qu'un second toucher au même endroit ne choisisse pas une autre pastille. Sans JavaScript, cette protection n'existe pas.
- « Ranger le ticket » recharge la page sans animer la sortie du papier, contrairement au ticket en ligne.
- Pas vérifié sur un vrai téléphone, ni avec un lecteur d'écran. Aucun membre n'a essayé.
- Observation à vérifier sur la vraie fiche : dans la page du prototype, le ticket actuel dépasse d'une dizaine de pixels à 390 px en texte à 135 % sous WebKit.

## Comparer avec le retour à 14 jours (issue 140)

Le chiffre de départ est `retour14Jours` (`docs/mesure-audience.md`) : parmi les membres dont le premier tampon a 14 jours complets de recul, la part qui a tamponné un autre jour dans ces 14 jours. Il sort de la base, en agrégat, sans suivi ajouté.

Si le ticket court est un jour activé pour tous :

- relever `retour14Jours` sur les membres dont le premier tampon précède l'activation, puis sur ceux dont le premier tampon la suit, une fois leurs 14 jours écoulés ;
- lire en même temps, toujours en agrégat et depuis la base, la part des tampons avec une boisson renseignée, avant et après ;
- ne conclure que si chaque groupe compte assez de membres pour que l'écart ne tienne pas à deux ou trois personnes ; sinon écrire « pas concluant ».

C'est une comparaison avant et après, pas un test A/B : une ouverture de café, la météo ou les vacances peuvent expliquer un écart. Aucun événement de mesure, aucun identifiant et aucune boisson ne partent vers l'outil d'audience.
