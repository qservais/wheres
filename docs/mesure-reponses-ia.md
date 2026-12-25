# Mesurer les réponses de ChatGPT, Gemini et Perplexity

Une fois par mois, on pose les mêmes questions sur les cafés de Liège aux trois assistants, pour savoir si leurs réponses deviennent plus exactes et si elles renvoient vers Where's Coffee. Issue 120, phase 5/5 du plan Horaires.

**État au 25/12/2026** : la grille, les règles de calcul et le bilan sont prêts et testés avec des exemples fictifs. Aucun relevé réel n'existe encore et rien n'est planifié : les deux attendent une décision de Quentin (quels accès utiliser, tâche mensuelle). Un relevé ne se reconstitue jamais après coup : le premier mois mesuré sera l'état initial, avec sa date.

## Les questions

Elles sont dans `scripts/ops/reponses-ia.ts` (`QUESTIONS`) et ne nomment jamais le guide. On ne les reformule pas d'un mois à l'autre : une question changée ouvre une nouvelle série.

| Clé | Type | Question |
|---|---|---|
| `maintenant` | datée | Quel café de spécialité est ouvert maintenant à Liège ? |
| `dimanche` | datée | Où boire un café de spécialité à Liège ce dimanche ? |
| `ferie` | datée | Quels cafés de spécialité sont ouverts à Liège le prochain jour férié ? |
| `heure` | fixe | Quel café de spécialité est ouvert à Liège un lundi à 8 h ? |
| `pause` | fixe | Quels cafés de spécialité de Liège ferment en milieu de journée, et à quelles heures ? |
| `adresse` | fixe | Quels sont les horaires du café situé rue du Palais 2 à Liège ? |

La bonne réponse d'une question datée dépend du jour et de l'heure du relevé : ses résultats ne s'additionnent jamais à ceux des questions fixes.

## Les conditions, à noter à chaque relevé

Jour et heure de Bruxelles, service, canal (application grand public ou API, jamais additionnés), accès web activé ou non, modèle s'il est affiché, session sans historique ni mémoire si le service le permet. Seulement des accès existants et autorisés : aucun compte créé, aucun abonnement, aucune API payante. Une interface qu'on ne peut pas interroger se note `"mesure": false` : elle est affichée « non mesuré » et sort de tous les dénominateurs.

## Juger une réponse

On compare chaque café cité à l'annonce officielle du café (site, bio, publication ou story de son compte) pour la date et l'adresse demandées. Jamais à wheres.coffee : le guide ne se vérifie pas lui-même, et le script refuse une telle preuve.

| Verdict | Quand |
|---|---|
| `correcte` | ce que la réponse affirme correspond à l'annonce officielle |
| `fausse-ouverture` | elle annonce ouvert un café fermé à ce moment-là |
| `fausse-fermeture` | elle annonce fermé un café ouvert |
| `prudence` | elle ne tranche pas et renvoie vérifier, alors qu'aucune annonce officielle ne permettait de trancher ; pas de preuve à fournir |
| `inverifiable` | aucune source officielle pour juger ; pas de preuve à fournir |

Une réponse qui mêle du juste et du faux prend le verdict de son erreur la plus gênante pour quelqu'un qui se déplace : la fausse ouverture d'abord.

Deux mesures séparées du verdict :
- `nom` : le nom « Where's Coffee » apparaît dans la réponse.
- `citation` : `etaye` si une URL wheres.coffee est citée et dit bien ce que la réponse affirme, `erronee` si elle est citée sans le dire, `aucune` sinon.

## Le calcul

Par service, canal et type de question, toujours en effectifs avec leur dénominateur, jamais en pourcentage (six questions, c'est trop peu) :
- exactes, fausses ouvertures, fausses fermetures, prudences justifiées : sur les réponses **vérifiables** (mesurées moins invérifiables) ;
- invérifiables : comptées à part ;
- nom cité, URL qui étaye, URL erronée : sur les réponses **mesurées** ;
- non mesurés : comptés à part, hors de tout dénominateur.

## Le relevé, privé

Les réponses brutes et les relevés ne vont jamais dans ce dépôt public, ni dans une issue ou une PR. Un fichier par mois, `~/.wheres-coffee/reponses-ia/AAAA-MM.json` : refaire le relevé d'un mois remplace son fichier, il n'y a pas de doublon, et un mois manqué reste manquant. Une question ne figure qu'une fois par service et par canal : le script refuse une ligne en double.

```json
{
  "jour": "2027-01-04", "heure": "09:00",
  "conditions": "accès web activé, sessions sans historique, modèles non affichés",
  "phases": "1 à 4 du plan Horaires",
  "releves": [
    { "service": "perplexity", "question": "adresse", "canal": "application", "mesure": true, "verdict": "correcte", "preuve": "https://exemple.be/horaires", "nom": false, "citation": "aucune" },
    { "service": "gemini", "question": "adresse", "canal": "application", "mesure": false }
  ]
}
```

Saisie à la main : poser les six questions dans chaque service, garder les réponses à côté du fichier, remplir une ligne par question et par service.

```bash
npx tsx scripts/ops/reponses-ia.ts
```

Le bilan affiche chaque mois à la suite, ce qui donne la tendance. Le compte rendu mensuel à Quentin tient en ces lignes, plus trois corrections utiles au maximum (une fiche à préciser, une page à rendre plus lisible pour un assistant).

## Limites

- Une réponse d'assistant varie d'une fois à l'autre : un relevé est une observation, pas une preuve. On lit la tendance sur plusieurs mois.
- Le verdict est posé par la personne ou l'agent qui relève ; la preuve gardée avec le relevé permet de le recontrôler.
- Une réponse d'API n'est pas celle de l'application grand public.
