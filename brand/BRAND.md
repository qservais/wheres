> **Périmé.** Première charte (vert forêt, Fraunces), remplacée par la charte riso. À lire : `docs/DESIGN-SYSTEM.md`. Gardé pour l'historique du tracé du logo.

# Where’s Coffee? — marque (concept 6C)

Sources : `~/Downloads/wheres-coffee-brief.html` (section Identité, bloc ASSETS) et la spec V1.
Tout est régénérable :

```sh
npm --prefix brand install
node scripts/extract-brand.mjs      # data URI du brief → brand/reference/*.png
node scripts/vectorize-brand.mjs    # tracé + comparaisons + public/brand/*
```

## Fichiers

| Fichier (`public/brand/`) | Usage |
|---|---|
| `logo-6c.svg` | Wordmark empilé, vert forêt. Logo principal (en-tête, pages éditoriales). |
| `logo-6c-cream.svg` | Même tracé en crème, sur fond forêt ou photo sombre. |
| `logo-6c-mono.svg` | `fill="currentColor"`, à intégrer inline (espresso, noir, blanc…). |
| `logo-compact.svg` / `-cream` | Tuile W + wordmark sur une ligne. Barres étroites, pied de page, e-mails. |
| `w.svg` / `w-cream.svg` | Monogramme W seul : avatar, puces, filigrane. |
| `favicon.svg`, `favicon-32.png` | W crème sur tuile forêt arrondie (option B du brief). |
| `favicon-180.png` | apple-touch-icon, plein cadre (iOS arrondit lui-même). |
| `icon-192.png`, `icon-512.png`, `icon-maskable-512.png`, `manifest.webmanifest` | PWA. Le W du maskable tient dans la zone sûre (cercle 80 %). |
| `marker.svg` / `marker-visited.svg` | Marqueur carte 48×60, ancre en bas au centre (24, 58). Le visité/sélectionné est orange avec une pastille ✓ forêt. Contour crème de 2 px pour les tuiles foncées. |
| `stamp-template.svg` | Tampon de ville à l’encre (filtre SVG). Placeholders `{{CITY}}`, `{{COUNTRY}}`, `{{DATE}}` en `<text>`/`<textPath>` : à intégrer **inline** pour que la police Inter du site s’applique. |
| `stamp-liege.svg` | Exemple Liège · Belgique · 20 · 12 · 2026, texte vectorisé (utilisable en `<img>`). |
| `og-default.png` | 1200×630 : wordmark + « Find your next favourite coffee. » |

`brand/src/` contient les tracés bruts, `brand/compare/` les contrôles visuels et `brand/preview.html` / `preview.png` la planche complète.

## Fidélité du tracé

Le tracé vient de potrace : suréchantillonnage ×4, seuillage, puis svgo. Chaque forme fait un seul `path` en `evenodd`, avec une viewBox serrée sur l’encre.

- **Wordmark 6C** : source = planche « Logo system », version forêt sur crème (540 px de large, la plus grande disponible). IoU de 99,5 % avec la référence seuillée. Les contre-formes (e, o, ?) sont justes. Voir `brand/compare/wordmark-compare.png` (référence | SVG | écarts : rouge = manque, bleu = excès).
- **W** : source = favicon de référence. IoU de 99,7 %. Voir `brand/compare/w-compare.png`.
- **Limite** : les références sont des rasters de génération IA d’environ 540 px. Au-delà d’environ 1500 px de rendu, on voit encore de micro-facettes (moins de 0,5 px de référence) aux jonctions fût/bras du « h », du « r » et des « ff ». Elles viennent de la source, pas d’une réinterprétation. Pour un master d’impression grand format, il faudrait un redessin manuel des courbes à partir de ce tracé.
- **Une ligne** (`logo-compact`) : ce sont les mêmes lettres. Les deux lignes « where’s » et « coffee? » sont posées côte à côte et alignées sur leur ligne de base, sans police ni lettre redessinée. Le brief ne montre pas de version horizontale : c’est une proposition à valider.

## Règles d’usage

- **Zone de protection** : 0,13 × la hauteur du wordmark sur chaque côté (≈ hauteur du point du « ? »). Pour le W, 0,25 × sa largeur.
- **Tailles minimales testées** (planche `preview.png`) :
  - wordmark empilé : 96 px de large à l’écran, 25 mm en impression. À 64 px l’apostrophe et les contre-formes se bouchent.
  - compact : 24 px de haut.
  - W / favicon : 16 px, lisible (voir `brand/compare/favicon-sizes.png`, rendus 16/24/32/48 agrandis).
  - marqueur : 36 px de large (24 px reste lisible mais serré).
- Fond : forêt sur crème, crème sur forêt. Pas de logo orange, pas de contour, pas de déformation, pas de rotation (seul le tampon est incliné de −6°), pas de tasse ajoutée.
- L’orange reste ponctuel : CTA, état visité, liens d’action.

## Couleurs et contrastes (WCAG 2.x)

| Couleur | Hex |
|---|---|
| Vert forêt | `#143D25` |
| Crème | `#F5E9D4` |
| Orange brûlé | `#D45C1B` |
| Espresso | `#25251D` |
| Orange texte (dérivé) | `#AA4A16` |

| Paire | Ratio | Verdict |
|---|---|---|
| Forêt / crème | 10,14:1 | AAA |
| Espresso / crème | 12,85:1 | AAA |
| Orange / crème | 3,27:1 | AA uniquement pour le grand texte (≥ 24 px ou ≥ 18,66 px gras) et les éléments graphiques |
| Blanc / orange (CTA) | 3,93:1 | AA grand texte seulement : libellé du CTA ≥ 18,66 px gras |
| Crème / orange | 3,27:1 | idem, préférer le blanc sur un CTA |
| Orange texte `#AA4A16` / crème | 4,73:1 | AA texte courant |
| Orange / forêt | 3,10:1 | graphique uniquement (ex. marqueur visité sur une tuile foncée) |
| Espresso / forêt | 1,27:1 | interdit |

## Polices (proposition, alignée sur `src/styles/tokens.css`)

- **Titres : Fraunces** (Undercase Type, SIL OFL 1.1). Serif « old style » variable avec un axe `SOFT` qui arrondit les empattements. Réglée sur `SOFT 100`, gras 700–800, elle reprend la serif douce et charnue des titres de la maquette (« Find your next favourite coffee. ») et dialogue avec les terminaisons rondes du lettrage 6C sans le copier.
- **UI et contenu : Inter** (Rasmus Andersson, SIL OFL 1.1). Très lisible aux petites tailles, chiffres tabulaires pour les compteurs du passeport, couverture latine étendue (international). Elle reste neutre à côté du logo très expressif, ce que demande le brief (« sans-serif lisible pour UI et contenu »).
- Les deux polices sont auto-hébergeables en woff2 (paquets `@fontsource`), sans appel à Google Fonts. Le tampon et l’OG utilisent Fraunces 800 et Inter 600/700, vectorisées au build via opentype.js.
