# Boutique · Mauvaises habitudes

24 dessins originaux en deux séries. Chaque fichier contient des tracés autonomes sur fond transparent, au format 512 × 512. Les aplats remplacent le grain des planches. La colonne coût indique le montant débité pour cette seule pièce.

## Intégration par Claude

- Sortir le lot 01 dès intégration et contrôles au vert. Garder les anciennes références, les prix et les acquisitions. Le dessin Moka rétro est distinct de moka. Aucun lien avec les offres partenaires.
- Garder le lot 02 en réserve dans ce dossier, hors de public et du registre actif. Cible proposée le 27 janvier 2027, heure de Bruxelles, pour espacer les deux séries d’un mois. Ce dépôt est public, la réserve ne constitue pas un secret. Ne pas publier ce lot dans la boutique avec le premier.
- Copier uniquement les SVG actifs dans public/brand/stickers/premium/ avec leur nom d’origine. ID = nom de fichier sans extension. Raccorder le registre dans src/lib/stickers.ts et les prix dans src/domain/shop.ts. Les stickers restent disponibles après la sortie suivante. Ne pas en faire des badges de visite.
- Dans la boutique, mettre la série du mois en avant, puis le reste du catalogue. Rendu sur fond uni, découpe entière, nom et prix en texte HTML. Présenter les trois évolutions ensemble en premier. Montrer la phrase et l’état avant confirmation, puis le nouveau solde. Garder le parcours d’échange existant.
- Solo → Doppio → Turbo. Chaque étape se paie séparément et toutes restent dans la collection. Total 525 woffees. Montrer la pièce verrouillée avec « Obtiens d’abord Solo » ou « Obtiens d’abord Doppio ». Contrôler le prérequis côté serveur dans la même opération atomique que le débit. La chevalière est indépendante et purement décorative. Aucune incidence sur rang, couronnes ou gains.
- Vérifier les règles dans PRODUCT et DECISIONS, documenter la nouvelle fourchette premium. Tester solde exact et insuffisant, double appui simultané, prérequis absent, achat direct d’une pièce en réserve, consultation après acquisition et anciens achats. Contrôler la planche, le partage, le mode app et le site à 320, 390 et 1280 px. Relire les accents et afficher les noms en clair même si le dessin est petit.
- En cas de retour arrière, retirer les nouvelles ventes tout en conservant les visuels des pièces acquises, leurs ID et le journal. Ne modifier aucun solde manuellement.
- Pour chaque mois suivant, préparer 12 créations distinctes et un manifeste sur ce modèle. Un seul lot mis en avant. Aucun tirage aléatoire ni retrait de collection. La série 02 et ses prix sont des propositions, sans publication automatique. Pas de nouveau système d’épinglage dans cette livraison.

## Lot 01 · Mauvaises habitudes

| Dessin | Nom | Woffees | Requis | Phrase |
|---|---|---:|---|---|
| <img src="drop-01/premium-solo.svg" width="92" alt=""> | [Solo](drop-01/premium-solo.svg) | 75 | Libre | Un seul. Pour commencer. |
| <img src="drop-01/premium-doppio.svg" width="92" alt=""> | [Doppio](drop-01/premium-doppio.svg) | 150 | Solo | J’avais dit un seul café. Pas un seul shot. |
| <img src="drop-01/premium-turbo.svg" width="92" alt=""> | [Turbo](drop-01/premium-turbo.svg) | 300 | Doppio | J’entends les couleurs. |
| <img src="drop-01/premium-terrasse.svg" width="92" alt=""> | [En terrasse](drop-01/premium-terrasse.svg) | 120 | Libre | Même quand il fait 8 degrés. |
| <img src="drop-01/premium-oat-couture.svg" width="92" alt=""> | [Oat Couture](drop-01/premium-oat-couture.svg) | 180 | Libre | Le supplément avoine, c’est du luxe. |
| <img src="drop-01/premium-ardoise.svg" width="92" alt=""> | [Sur mon ardoise](drop-01/premium-ardoise.svg) | 150 | Libre | Tu me connais, je passe demain. |
| <img src="drop-01/premium-moka-retro.svg" width="92" alt=""> | [Moka rétro](drop-01/premium-moka-retro.svg) | 120 | Libre | À l’italienne, évidemment. |
| <img src="drop-01/premium-hors-service.svg" width="92" alt=""> | [Hors service](drop-01/premium-hors-service.svg) | 200 | Libre | Merci de revenir après mon café. |
| <img src="drop-01/premium-decaf.svg" width="92" alt=""> | [Décaf](drop-01/premium-decaf.svg) | 250 | Libre | Personne n’est obligé de le savoir. |
| <img src="drop-01/premium-ca-moud.svg" width="92" alt=""> | [Ça moud](drop-01/premium-ca-moud.svg) | 160 | Libre | Doucement mais sûrement. |
| <img src="drop-01/premium-derniere.svg" width="92" alt=""> | [La dernière](drop-01/premium-derniere.svg) | 200 | Libre | C’est ce que tu disais au précédent. |
| <img src="drop-01/premium-chevaliere.svg" width="92" alt=""> | [La chevalière 999](drop-01/premium-chevaliere.svg) | 999 | Libre | Aucun avantage. Aucune réduction. Absolument rien. Mais regarde cette bague. |

## Lot 02 · Ça va très bien (proposition)

| Dessin | Nom | Woffees | Requis | Phrase |
|---|---|---:|---|---|
| <img src="drop-02/premium-ca-va.svg" width="92" alt=""> | [Ça va](drop-02/premium-ca-va.svg) | 75 | Libre | C’est la table qui tremble. |
| <img src="drop-02/premium-ca-va-fort.svg" width="92" alt=""> | [Ça va !](drop-02/premium-ca-va-fort.svg) | 150 | Ça va | J’ai cligné des yeux mardi. |
| <img src="drop-02/premium-tres-bien.svg" width="92" alt=""> | [Ça va très bien](drop-02/premium-tres-bien.svg) | 300 | Ça va ! | J’ai fini demain. |
| <img src="drop-02/premium-serre.svg" width="92" alt=""> | [Café serré](drop-02/premium-serre.svg) | 140 | Libre | Encore un tour de vis ? |
| <img src="drop-02/premium-pain-au-choc.svg" width="92" alt=""> | [Pain au choc](drop-02/premium-pain-au-choc.svg) | 160 | Libre | La prise est comprise. |
| <img src="drop-02/premium-petit-noir.svg" width="92" alt=""> | [Le petit noir](drop-02/premium-petit-noir.svg) | 180 | Libre | Tenue de soirée dès 7 h. |
| <img src="drop-02/premium-emporter.svg" width="92" alt=""> | [À emporter](drop-02/premium-emporter.svg) | 200 | Libre | Ils ont pris la tasse aussi. |
| <img src="drop-02/premium-filtre.svg" width="92" alt=""> | [Café filtre](drop-02/premium-filtre.svg) | 150 | Libre | Je vois la vie en marc. |
| <img src="drop-02/premium-chaussette.svg" width="92" alt=""> | [Jus de chaussette](drop-02/premium-chaussette.svg) | 120 | Libre | Pur coton, pure origine. |
| <img src="drop-02/premium-mort-de-soif.svg" width="92" alt=""> | [Mort de soif](drop-02/premium-mort-de-soif.svg) | 220 | Libre | Un dernier pour la route. |
| <img src="drop-02/premium-sans-pression.svg" width="92" alt=""> | [Sans pression](drop-02/premium-sans-pression.svg) | 250 | Libre | Tout est sous contrôle. |
| <img src="drop-02/premium-royal-flush.svg" width="92" alt=""> | [Royal Flush](drop-02/premium-royal-flush.svg) | 999 | Libre | Le seul trône que tes woffees peuvent acheter. |

