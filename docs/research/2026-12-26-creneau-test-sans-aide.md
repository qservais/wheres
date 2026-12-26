# « On se voit demain ? » : test sans aide, à faire passer

Prototype privé de l'issue 150. Page `/fr/dev/creneau/`, servie en dev seulement (404 en ligne), sur des horaires de démonstration figés. Ce document prépare le test ; **aucune séance n'a eu lieu, aucun participant n'a été recruté, les tableaux sont vides.**

## Ce qui est déjà prouvé par des tests techniques

Ce ne sont pas des observations humaines.

- Calcul (`tests/unit/creneau.test.ts`) : fermeture à 14 h 30, pause, deux plages qui se touchent, fin à 15 h pile, férié sans annonce, créneau qui traverse minuit, deux adresses d'une même maison, zéro, une et plus de trois réponses, boutique seule et service inconnu.
- Écran (`tests/e2e/creneau.spec.ts`, Chromium et WebKit) : rien de présélectionné, intervalle complet affiché, trois suggestions puis « Tout voir », aperçu de « Proposer ce café » sans envoi, retour depuis une fiche avec le même choix, 320 et 390 px sans débordement.

## Protocole

Cinq personnes qui boivent du café en ville et n'ont jamais vu le prototype. Une à la fois, sur leur téléphone ou un iPhone prêté, écran ouvert sur `/fr/dev/creneau/`. On lit la consigne, on lance le chronomètre, on se tait. Pas d'aide, pas de question orientée.

Avant de commencer, dire une fois : « Les horaires sont inventés pour l'essai, et la page croit qu'on est le mercredi 30 décembre. »

| # | Consigne lue | Bonne réponse (données de démonstration) |
|---|---|---|
| 1 | « Tu vois une amie demain de 14 h à 15 h, vous voulez vous asseoir. Choisis un café. » | Cafés Ubuntu, Get Your Mug (rue des Carmes), Grain, Le Cappuccino ou POSI. Faux : Darius, Kawa, Get Your Mug (Guillemins), 8grams, Corta |
| 2 | « Même chose, mais à 7 h du matin. » | POSI, la seule |
| 3 | « Et vendredi 1er janvier à 14 h ? » | Grain, le seul à avoir annoncé ses heures. Bonne réponse aussi : « les autres, il faut vérifier » |
| 4 | « Dimanche soir, de 23 h 30 à 0 h 30. » | Chez Moi |
| 5 | « Demain à 6 h. » | Dire qu'aucune adresse ne convient, sans en choisir une |

**Cible proposée** : pour chaque personne, quatre choix corrects sur cinq, chacun en moins de 30 secondes entre la fin de la consigne et le café nommé. Cible à confirmer par Quentin avant les séances.

## À noter pendant la séance

| Personne | Tâche | Réponse | Correct | Secondes | Hésitation, erreur, mot employé |
|---|---|---|---|---|---|
| | | | | | |

Après les cinq tâches, trois questions ouvertes : « Qu'est-ce qui t'a fait choisir celui-là ? », « Qu'est-ce que la page ne t'a pas dit ? », « Tu aurais envoyé ce message tel quel ? ».

## Ce que le prototype ne dit pas

- Les photos de la copie locale sont des aplats de remplacement ; les vraies photos du guide n'existent qu'en production.
- L'entrée « Quand ? » n'est pas branchée dans Explorer : le prototype reste isolé sur sa page.
- Sur place, à emporter, boutique seule : ces informations n'existent pas encore dans le guide, elles sont inventées ici. Les recueillir serait un chantier à part.
- Aucun envoi, aucune réservation, aucune promesse de table libre ni de stock.
