# Where's Coffee?, app iPhone V3, lot C : la fiche complète

**Conditions communes.** Simulateur iPhone 18 Pro, iOS 27.3, build Debug. L'heure des écrans est fixée au 28 décembre 2026 à 11 h ; la barre d'état affiche 9:41 par réglage du simulateur. Tout est dessiné en SwiftUI.

**Tout est inventé.** Café Exemple, Comptoir Fictif et leurs voisins n'existent pas : noms, adresses, horaires, prix, distinction, textes, membres (lea-fictive, noe-fictif, zoe-fictive), avis, réponse, visites, bon et journal ont été écrits pour l'essai. Les photos sont des dessins. L'état connecté vient d'un faux site local. Aucun vrai café, aucun vrai membre.

## Images

| Fichier | Écran et état |
|---|---|
| `01-fiche-riche-connecte.webp` | Haut de la fiche, membre connecté avec un bon valable ici |
| `02-infos-horaires.webp` | Infos, amenées aux horaires par un toucher sur la ligne d'ouverture |
| `03-infos-avis.webp` | Les avis ; celui d'un membre bloqué est absent |
| `04-infos-habitues-alentours.webp` | Habitués, cafés à côté |
| `05-les-prix.webp` | La carte, recherche et raccourcis |
| `06-journal.webp` | Journal du membre |
| `07-photo-plein-ecran.webp` | Photo en grand |
| `08-fiche-pauvre.webp` | Un dessin, ni horaires, ni carte, ni avis, visiteur |
| `09-fiche-pauvre-sans-carte.webp` | La même, Les prix |
| `10-avis-illisibles.webp` | Connecté, le site répond 503 : aucun avis montré |
| `11-texte-maximal.webp` | Plus grande taille de texte, le nom du café reste dans la barre |
| `12-repli-sans-verre.webp` | Rendu prévu avant iOS 26, forcé sur iOS 27.3 |

## Vidéos

Changements lancés par un script, vitesse réelle, sans son.

| Fichier | Ce qu'on voit |
|---|---|
| `v1-photo-vers-fiche-coeur-signet.mp4` | Accueil, la fiche s'ouvre, cœur donné, signet rempli, image suivante |
| `v2-selecteur-et-positions-gardees.mp4` | Infos, Les prix, Journal, puis retour : le sélecteur reste collé, chaque vue reprend sa place |
| `v3-infos-de-haut-en-bas.mp4` | Horaires, avis, habitués, liens |

## Non vérifié

- Un vrai iPhone, un petit et un très grand écran, une version d'iOS plus ancienne.
- VoiceOver à l'écoute : seul l'arbre d'accessibilité a été lu.
- Une vraie session de membre sur le vrai site.
