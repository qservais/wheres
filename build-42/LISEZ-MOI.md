# Captures de l'app iPhone, version 1.0.0 (42)

- App : commit `0b586eb3`. Site en ligne : commit `6e9faef6`.
- Images prises dans le simulateur iOS, avec la version d'essai du même code. Ce n'est pas un vrai iPhone.
- `iphone-390/` : 1170 × 2532 px (390 pt de large). `iphone-se/` : 750 × 1334 px (375 pt de large).
- Membre, visites, soldes et notifications sont inventés. Les cafés, photos et horaires viennent du guide public.
- Cette branche ne contient que des captures. Elle ne se fusionne jamais.

## À reprendre en premier : « À bientôt ! », en bas de la fiche d'un café

Quentin n'aime pas ce dessin. Image : `iphone-se/00-fiche-bas-a-bientot.png` (la version 390 suit).

- Dessin dans l'app : `mobile/ios/App/App/Assets.xcassets/Ame/Mascotte/GrainPose-welcome.imageset/grainpose-welcome.svg`.
- Le même sur le site : `public/brand/mascots/12-welcome.svg`.
- Mise en place : `FicheFoot` dans `mobile/ios/App/App/Fiche/Autour.swift`. Dessin en 140 × 140 pt, sur un papier Crema penché de 3°, posé sur l'aplat Cobalt.
- Le texte de la pancarte est écrit par l'app, pas dans le SVG. La pancarte doit donc rester vide, avec la place pour « À bientôt ! » sur une ligne.
- Le même dessin sert dans Moi (« Bienvenue ! ») et dans les réglages (« À bientôt ! »). Le remplacer les change aussi.

## Écrans

| Fichier | Écran | 390 | SE |
|---|---|---|---|
| `00-fiche-bas-a-bientot` | Bas de la fiche, « À bientôt ! » | à venir | oui |
| `01-accueil` | Accueil | oui | |
| `02-ou-es-tu-le-plus-proche` | Tampon : « Où es-tu ? », le café le plus proche en tête | oui | |
| `02b-tampon-sur-place` | Tampon : tout près d'un seul café | oui | |
| `03-fiche-haut` | Haut de la fiche, Instagram sous les onglets | oui | oui |
| `04-fiche-on-y-trouve-horaires` | « On y trouve » et horaires | oui | oui |
| `05-fiche-journal-cachet` | Journal de la fiche, cachets | oui | oui |
| `06-fiche-y-aller` | « Y aller avec… » | oui | oui |
| `07-peristyle-aujourdhui` | Le Péristyle, bande « Aujourd'hui », vu au 1er janvier | oui | oui |
| `08-carte` | Carte, crédit replié derrière le « i » | oui | |
| `09-carte-epingle` | Carte, épingle choisie | oui | |
| `10-echange-sticker` | Échange d'un sticker | oui | oui |
| `11-echange-fait` | Sticker échangé | oui | oui |
| `12-passeport-couverture` | Couverture du passeport | oui | oui |
| `13-passeport-document` | Mon document | oui | |
| `14-moi` | Moi | oui | oui |
| `15-moi-couronnes` | Mes couronnes | oui | oui |
| `16-fiche-sources-ouvert` | « Sources et crédits » ouvert | oui | |

## Vidéos

- `videos/tamponner-un-cafe.mp4` : de l'Accueil au ticket « Tamponné ! ».
- `videos/fiche-puis-y-aller.mp4` : Accueil, fiche, puis « Y aller ».
- L'échange d'un sticker suit.

## Ce qui n'est pas montré

- La Boutique et les bons : les offres de démonstration sont inventées et portent le nom de vrais cafés.
- Le très grand texte, VoiceOver, le mode hors ligne et les écrans d'un visiteur non connecté.
- L'ouverture réelle de Google Maps, Plans ou Waze.
