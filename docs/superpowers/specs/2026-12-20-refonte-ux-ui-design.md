# Refonte UX/UI Where's Coffee — 16 remarques de Quentin (20 décembre 2026)

Complète la spec V1 (`2026-12-20-wheres-coffee-v1-design.md`).

## Intention
Faire du site un média café vivant et ludique : sections moins stériles, plus de vert qui jure, un passeport qui soit un vrai carnet, une barre animée. Règles inchangées : mobile d'abord, rien d'inventé, aucune donnée Google, Liège seulement.

## Déjà fait (vérifié, pas en ligne)
- `TabBar` unique, variante fiche (À visiter · J'y suis allé · Passeport) ; bloc « Mon passage ici ».
- E-mail de connexion, Connexion, À visiter, Remplir dans la DA.
- Commentaires méta retirés ; règles de césure ; llms.txt, llms-full.txt, /maillage.json, `src/lib/linking.ts`.
- En cours : vérification des faits via TripAdvisor (piste seulement, confirmation sur source officielle).

## Décisions de Quentin
| Sujet | Décision |
|---|---|
| Passeport | Carnet feuilleté, page qui se courbe en 3D et suit le doigt ; intercalaires de couleur sur la tranche. Fini le 1/6 en slide. |
| Barre | « Bulle qui s'étire » (21st Bottom Menu) : onglet actif = pastille Tomate qui s'élargit avec le libellé. Repli en grain conservé, même animation sur les deux variantes. |
| Vert | Supprimé. États positifs en aplat Miel + texte cobalt, woffees en pastille Miel. Palette : crème, cobalt, Tomate, Miel, Praline. |
| Mascotte | Garde-robe par moment, trait cobalt façon garçon à la casquette : casquette + carte, tampon, sac, loupe, valise. |
| Carte | Plan papier imprimé (crème, rues cobalt, Meuse bleue, parcs Miel pâle, grain, plis), marqueurs tampons/punaises. |
| Itinéraire | « Y aller » ouvre un menu : Google Maps, Plans, Waze, Citymapper (carte + fiches). |
| Paperwork | Titres de section seulement (étiquette papier déchirée scotchée, inclinée) ; grands titres en Bowlby net. |
| Page Liège | Une mise en page par rubrique avec bandeau couleur : grandes cartes, liste compacte, carrousel, grille de stickers, séparées par le damier. |
| Ton | Pote barista, tutoiement partout (site, e-mail, stickers, erreurs). |

## Mes choix (à corriger si besoin)
- Icônes de barre redessinées maison (trait cobalt 2,25 px, un détail café chacune) : boussole-grain, plan plié + punaise, carnet + tampon, casquette.
- Sections stériles : au moins un élément vivant chacune (étiquette, mascotte, note feutre utile, aplat, photo), un seul aplat par écran.
- Page courbée en CSS 3D + Pointer Events maison, 2-3 bandes ; fondu si `prefers-reduced-motion` ou sans JS ; intercalaires = liens ancres.
- Carte : style MapLibre maison + overlay papier et plis en CSS (`pointer-events:none`).
- Itinéraire : liens universels sans clé (google.com/maps/dir, maps.apple.com, waze.com/ul, citymapper.com/directions).
- Tutoiement aussi dans l'e-mail ; mentions légales et confidentialité restent au vouvoiement.

## Approches pour le passeport
1. CSS 3D maison (choisie) : léger, dans la DA, sans dépendance.
2. StPageFlip / turn.js : plus réaliste, lourd, difficile à styler.
3. Scroll-snap vertical avec pli : simple, mais pas la sensation de tourner une page demandée.

## Non-objectifs
Pas de nouvelle ville, de nouveau badge, de changement de schéma ou d'API ; aucun contenu TripAdvisor ou Google.

## Contraintes
360-430 px d'abord, contraste AA, reduced-motion, tests existants verts, captures 390 px de chaque écran avant mise en ligne.
