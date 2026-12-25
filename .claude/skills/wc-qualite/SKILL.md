---
name: wc-qualite
description: Contrôle la qualité du guide Where's Coffee? et propose les priorités. À utiliser quand Quentin demande « qu'est-ce qu'on doit améliorer cette semaine ? », un audit, un rapport, les fiches à compléter ou les horaires à revérifier. Pour corriger ensuite, utiliser wc-gerer, wc-photos ou wc-fiche.
---

# Contrôler le guide

Commandes et règles : `docs/gestion.md`, lu depuis un dossier identique à `main`. Le vrai site demande `--env prod`.

1. **Priorités** : `audit priorites`. Toujours refaire le contrôle, ne pas relire un ancien rapport.
2. **Détail** d'un sujet : `audit voir --type <type>`. Les liens et les fichiers sont dans le rapport complet (`aReparer`).
3. **Rapport complet** : `npx tsx scripts/ops/rapport.ts --env prod`. Une page au plus, en français simple : à faire cette semaine (cinq actions au plus, avec la raison, l'effort et la phrase à dire), propositions en attente, anomalies nouvelles, réglées et restantes, fiches à compléter, chiffres comparés, idées éditoriales avec leur raison.
4. **Corriger** seulement à la demande, avec les règles de l'opération concernée. Un horaire ou un contact se vérifie sur une source officielle.
5. **Accepter** une anomalie : `audit ignorer`, seulement si Quentin le dit, avec sa raison.

Un chiffre masqué reste masqué : ne pas chercher à le déduire. Ne jamais citer un membre.
