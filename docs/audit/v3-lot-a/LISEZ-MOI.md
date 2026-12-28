# Where's Coffee?, app iPhone V3, lot A : dossier d'audit

Lot A : la navigation (quatre onglets, une pile chacun), le kit d'interface et le parcours Accueil, fiche, retour. Le reste de la fiche est un lot suivant.

**Conditions communes.** Simulateur iPhone 18 Pro, iOS 27.3, build Debug, contenu public du vrai site, visiteur non connecté : aucune donnée de membre. L'heure des écrans natifs est fixée au 28 décembre 2026 à 10 h 15 pour montrer des cafés ouverts ; les pages du site gardent l'heure réelle (la nuit), d'où « Fermé » sur la Carte. La barre d'état affiche 9:41 par réglage du simulateur.

« Natif » : dessiné en SwiftUI. « Web » : page du site dans le cadre natif (titre, retour et barre basse sont natifs).

## Images

| Fichier | Écran et état | Rendu |
|---|---|---|
| `01-accueil.webp` | Accueil au lancement, sans filtre | Natif |
| `02-accueil-filtres-actifs.webp` | Accueil, Matcha et Ouverts maintenant actifs, cochés, en tête | Natif |
| `03-feuille-filtres.webp` | Feuille des filtres | Natif |
| `04-recherche.webp` | Recherche « guillemins » | Natif |
| `05-fiche.webp` | Fiche d'un café, en haut | Natif |
| `06-carte-web.webp` | Carte, aucun café choisi | Web |
| `07-passeport-invite-web.webp` | Passeport d'un visiteur (passeport d'exemple) | Web |
| `08-boutique-invite-web.webp` | Boutique d'un visiteur | Web |
| `09-page-du-site-avec-retour-natif.webp` | Page « Notre méthode » ouverte dans l'onglet Passeport | Web |
| `10-accueil-texte-maximal.webp` | Accueil, plus grande taille de texte. Défaut connu : « Cathédrale » est coupé en deux lignes | Natif |
| `11-fiche-repli-sans-verre.webp` | Fiche avec le rendu prévu avant iOS 26, forcé sur iOS 27.3 | Natif |
| `12-passeport-sans-reseau.webp` | Passeport, site injoignable (adresse volontairement fausse) | Natif |

## Vidéos

Temps morts coupés, vitesse réelle, sans son.

| Fichier | Ce qu'on voit | Commande |
|---|---|---|
| `v1-fiche-et-retour-par-le-bord.mp4` | La photo d'Accueil devient la fiche, puis retour en glissant depuis le bord gauche, même position | Gestes simulés |
| `v2-grain.mp4` | La barre devient un grain en descendant, se rouvre en remontant, puis au toucher du grain | Gestes simulés |
| `v3-onglets-contexte-garde.mp4` | Accueil filtré et défilé, Carte, Passeport et une page dessus, Boutique, puis retour : Accueil et Passeport sont tels qu'on les a laissés | Changements d'onglet lancés par un script |

## Non vérifié

- Un vrai iPhone : fluidité, vibrations, réseau mobile. Les vidéos d'un simulateur ne prouvent pas la fluidité.
- Un petit et un très grand iPhone (17e, Pro Max), et une version d'iOS plus ancienne : le repli sans verre est seulement forcé.
- VoiceOver à l'écoute : seul l'arbre d'accessibilité a été lu.
- Une vraie connexion (Apple, Google, code par e-mail) dans l'app. Les parcours connectés ont été joués sur un site local avec un membre fictif ; ils ne figurent pas ici.
