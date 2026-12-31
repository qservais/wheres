# Accueil iPhone · troisième dossier de revue (#219)

Introduction « Le grain colle la une » dans l'app, corrections P1 et P2 de la revue à 8,7/10.

- **App** : commit `04993c20`, compilée en Debug, version 1.0.0, build 1. Rien n'a été envoyé sur TestFlight.
- **Simulateurs** : un iPhone de 390 points de large et un iPhone SE de 375 points. Aucun vrai iPhone.
- **Données de démonstration** : `scripts/demo-accueil.ts` de `d57862b8`, mardi 22/12/2026 à 11 h. Membres, visites, bons, sélection et cafés de Namur inventés. Les cafés de Liège sont vrais, avec leurs photos ; aucun ne porte une offre inventée.
- Les films du tampon tournent sur un faux site local, avec une visite inventée.
- Les gestes des films sont joués par des arguments de lancement, pas par un doigt.

## Planches

| Planche | Contenu |
|---|---|
| `01-avant-apres` | Explorer nomme la ville active et permet d'en changer ; « Voir le café » en très grand texte hors ligne ; sélection protégée derrière la barre, avec ses descriptions. L'après d'Explorer est pris à Namur, l'après du très grand texte une fois la page défilée. |
| `02-etats-390` | À la une, Comme d'hab, Dans ton carnet, hors ligne, très grand texte |
| `03-petit-iphone` | Huit états sur iPhone SE |
| `04-intro-premiere-a-la-une` | Première ouverture, image par image |
| `05-intro-quotidienne-comme-dhab` | Ouverture quotidienne, image par image |
| `06-intro-quotidienne-nouvelle-ville` | Ouverture quotidienne à Namur, image par image |
| `07-tampon-petit-iphone` | Le tampon, le ticket, puis la sortie, image par image |

## Films

| Film | Contenu |
|---|---|
| `intro-390-*`, `intro-petit-*` | Première ouverture et ouverture quotidienne, aux deux tailles : à la une, Comme d'hab, nouvelle ville, après une visite |
| `tampon-390`, `tampon-petit` | Visite confirmée, tampon, ticket. La sortie se voit sur `tampon-petit`. |
| `tampon-reduire-les-animations`, `reduire-les-animations` | Même visite et même ouverture avec « Réduire les animations » |
| `changement-idee` | Comme d'hab, On change, Cap sur ailleurs, et retour |
| `a-deux-pas` | « Autour de moi » à Namur, café et bon inventés |
| `explorer-changement-de-ville` | De Liège à Namur depuis Explorer |
| `selection-390`, `selection-petit` | La sélection, de l'Accueil à la fin de la liste |
| `retour-arriere-plan` | Retour dans l'app : l'introduction ne rejoue pas |

Pas refaits avec la dernière version : `intro-390-quotidienne-carnet`, `intro-petit-*-carnet`, `tampon-reduire-les-animations`, `reduire-les-animations`, `retour-arriere-plan`, `selection-petit`. Les trois films « carnet » ont l'ancien réglage du grain ou de la photo ; `tampon-reduire-les-animations` est d'avant le recentrage du « W? », qu'il ne montre pas.

## Durées

La partition dure 0,97 s chaque jour et 1,87 s la première fois. Si la page n'est pas prête, le grain attend, 6 secondes au plus. Dans les films, l'attente est allongée par l'enregistrement et par un Mac à court de mémoire : elle ne dit rien d'un vrai iPhone.

## Tests

- 27 suites Swift passées à ce commit. L'introduction est comparée à la scène web : 2280 places identiques.
- Copie locale de la suggestion : effacée le lendemain, absente dans une autre ville, effacée à la déconnexion et au changement de compte, hors ligne compris. Une ancienne copie avec un prénom est effacée. Ni position, ni bon.

## Limites et points non vérifiés

- Passer l'introduction d'un vrai toucher : seul le même code, déclenché au lancement, a été joué.
- VoiceOver, lien direct ouvert par iOS, notification et raccourci.
- Largeurs de 320 et 430 points avec cette version, paysage, iOS 16.
- « Retrouver mon idée » dans Explorer et la taille mesurée des zones tactiles.
- Cadrage par photo : la règle est là, mais un seul café de démonstration porte un réglage.
- Après une visite, l'ouverture quotidienne attend le réseau.
- Si l'attente atteint 6 secondes, la page apparaît avec son emplacement en pointillés, puis se remplit.
- À la première ouverture d'Explorer, l'heure du système peut rester foncée sur le Cobalt pendant 0,5 à 1 seconde sur ce simulateur. Non corrigé.
- La revue indépendante de cette version reste à faire.

Retour arrière : cette branche n'est pas fusionnée ; `main` et l'app en ligne n'ont pas changé.
