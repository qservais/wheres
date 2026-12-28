# Direction artistique et assets

Fait foi : `src/styles/tokens.css` pour les valeurs, `public/brand/` pour les dessins. Les apps natives lisent les mêmes valeurs dans `design/tokens.json`, vérifié contre `tokens.css` par un test (`docs/api-mobile.md`). `brand/BRAND.md` décrit une ancienne charte (vert forêt, Fraunces) et ne s'applique plus.

## Le style

Affiche imprimée en risographie : papier, encre, aplats, bords nets. Pas d'ombre, pas d'arrondi sur les cadres. Les choix sont des pastilles rondes et légères. Le ton est chaleureux et un peu drôle, jamais mignon à l'excès.

| Couleur | Valeur | Rôle |
|---|---|---|
| Crema | `#F5EDDA` | papier |
| Cobalt | `#2044B8` | encre, texte, traits, liens |
| Miel | `#F5C232` | action principale, réussite |
| Tomate | `#EC4C2F` | accent, gros texte seulement. Petit texte : `#B8381F` |
| Praline | `#F3A5BC` | stickers, aplats |
| Espresso | `#1B1714` | voile sur photo, stickers |

| Police | Usage |
|---|---|
| Bowlby One | titres et chiffres d'affichage |
| Inter | tout le reste. Texte courant 17 px, champs 16 px au moins, 12 px au plus petit |
| Permanent Marker | signature et courtes notes manuscrites |
| Anton, Righteous | dessins de secours des stickers et affiche QR, jamais ailleurs |

Aucune couleur ni police hors de cette liste. Contraste : 4,5:1 pour le texte, 3:1 pour le gros texte et les éléments utiles.

## Écrans

- Mobile d'abord : 320 px sans débordement, puis 390, 768 et 1280. Zone tactile de 44 px.
- Rien ne paraît présélectionné à l'ouverture d'une feuille. Une carte seule sur sa ligne est centrée. Les cartes voisines s'alignent.
- Une liste par ville ou quartier est bornée et prévoit des milliers d'entrées.
- **Barre du bas** : le grain flottant et sa transformation avec la pilule sont l'identité du produit. Ne jamais les retirer ni les remplacer par une barre fixe.
- **Mouvement** : le langage de l'intro, aplat qui monte, bord net, papier qui se pose, à l'ouverture comme à la fermeture. Jamais un simple fondu. Le mode « mouvement réduit » est respecté. Preuve dans WebKit (`AGENTS.md`).

## Kit d'interface

Les commandes ont un air de famille : mêmes hauteurs, mêmes rayons, mêmes filets, sur tous les écrans. Référence visuelle : `docs/design/interface-207-208/` (hybride et planche). Galerie des vrais composants et de leurs états, en dev : `/fr/dev/kit/`.

| Besoin | Composant | Usage |
|---|---|---|
| Action | classes `.act` (contour Cobalt) et `.act act-main` (aplat Miel), dans `tokens.css` | Une seule action principale par écran. Pilule de 54 px, jamais sous 52 |
| Action d'une ligne de liste, outil au-dessus d'une liste | `.act act-sm` | Pilule compacte de 44 px (Filtres, Accepter, Refuser). Jamais pour l'action de l'écran, sauf dans une rangée d'outils à deux boutons qui ne tiendraient pas en 54 px (Explorer : « Voir sur la carte » et « Autour de moi ») |
| Suppression | `.act act-danger` | Aplat Tomate foncé, après un avertissement écrit |
| Icône seule sur une photo | `.act-round` | Rond de 44 px. Nom accessible obligatoire, `aria-pressed` si c'est un état |
| Vues d'un même écran | `Seg.astro` | Des liens (`?vue=`), lisibles sans JS. Segment actif en pilule Cobalt. `scroll` quand la liste grandit (une vue par ville) |
| Ligne qui mène quelque part | `ActionRow.astro` | Icône nue, libellé, description ou valeur à droite, chevron, filet |
| Spécialité, attribut | `AttrChip.astro` | Pastille à contour fin. Lien seulement si la page existe. `pressed` : filtre à bascule (bouton, aplat Cobalt quand il est actif) |
| Ouvert ou fermé | `OpenRow.astro` (ligne entière), `OpenLine.astro` (dans une carte) | Le texte dit l'état, jamais la couleur seule |
| Passages et passeport | `PassTicket.astro` | Ticket Miel à bords nets. Jamais vide : rien avant le premier passage |

- **Où modifier** : les valeurs communes sont des rôles dans `src/styles/tokens.css` (`--action-h`, `--radius-control`, `--radius-seg`, `--icon-row`, `--hairline`, `--row-h`, `--paper-lo`). Une valeur se change là, une fois. `tests/e2e/kit.spec.ts` échoue si une action ne suit plus `--action-h`.
- **Exceptions** : seuls les commandes et les sélecteurs s'arrondissent. Photos, panneaux, feuilles et tickets gardent leurs bords nets. Le grain flottant ne fait pas partie du kit et ne change pas. L'ancien bouton rectangulaire (`.btn` et ses variantes) n'existe plus : `tests/unit/kit-seul.test.ts` échoue s'il revient dans `src/`. La liste « Que veux-tu signaler ? » reprend la ligne d'`ActionRow` en CSS global (`contrib.css`), parce que son formulaire est injecté dans d'autres pages.
- **Nouvel écran** : on prend ces composants. S'il manque un état, on l'ajoute au composant et à la galerie, pas à la page.

### Sur iPhone (V3)

Le même kit, en SwiftUI : `mobile/ios/App/App/Design/`. Galerie des composants et de leurs états, en Debug : `-WCKit YES`.

| Besoin | Nom |
|---|---|
| Couleurs, espacements, hauteurs | `T.cobalt`, `T.s4`, `T.tap`… Texte discret et filets se renforcent seuls en contraste accru |
| Titres (Bowlby One) | `.poster`, `.lead`, `.section`, `.bar` ; le texte prend les styles du système, tout suit la taille de texte de l'iPhone |
| Titre en très grand texte | `PosterText` : la plus grande taille où aucun mot ne se coupe, lignes serrées (`SectionTitle` s'en sert) |
| Mouvement | `Motion.touch`, `.change`, `.morph`, sans rebond ; `.beat`, le cœur qu'on donne, est le seul rebond |
| Vibration | `Haptic.choice` (un choix change), `.action` (une action part), `.success` (gain confirmé par le serveur) |
| Commandes | `ActStyle`, `PressStyle`, `FilterChip`, `Seg`, `NavRow`, `SearchField`, `OpenLine` |
| États | `StateMessage` (vide, à faire), `Unavailable` (lecture ratée : pas de réseau, service qui ne répond pas, page introuvable ; la cause est dite juste, avec une action), `Waiting`, `PageShape`, `OfflineBanner`, `Notice`. L'app ne parle jamais de « réponse du site » |
| Fiche | `App/Fiche/` : `FicheBlock`, `FicheLine`, `CafeRail`, `OutRow`, `HeartMark`, `BookmarkMark`, `Galerie` |
| Commande flottante | `.commandSurface(_:tint:)` : verre teinté de papier à partir d'iOS 26, aplat cerné de Cobalt avant et avec « Réduire la transparence ». Jamais sur du contenu |
| Carte | `MapCanvas` (fond et ronds du site, `carte-style.json` écrit par `node scripts/map-style.mjs`), `MapPanel` (panneau à trois hauteurs, aplat à bords nets ; son titre est celui de la section qu'on lit, « 4 cafés ici » puis « Ailleurs »), `CafeRow` comme dans les autres listes (café choisi : barre Cobalt, papier clair ; le Tomate reste à « Fermé »). Crédits toujours au-dessus du panneau. Le grain suit la liste dépliée, jamais la carte |
| Bas d'écran | La lecture s'arrête au-dessus de la barre par une tranche de papier, coupée net (`DockBar`) : aucun fondu, rien ne se lit ni ne se touche à travers. Repliée, la tranche descend avec le grain (`grain`, `grain-foot`), à 70 points du bord, et rend cette hauteur à la page. Un seul nombre mène la morphose (`Fold`) : pictos et mots s'éteignent, le papier se referme, et la pilule Cobalt de l'onglet roule jusqu'au centre, où elle couvre le tampon et devient le grain. Le Cobalt et le papier restent pleins du début à la fin ; à l'ouverture, le grain retourne à son onglet. Repli au-delà de 80 points du haut, réouverture sous 40 ou après 12 points de remontée. Seule la tranche bouge, jamais le contenu ; la fin de page garde toujours la même réserve (`DockRoom`) |
| Titre d'un écran | Un seul par écran. Racines : à gauche dans la barre. Collection ou lecture (planche, journal, année, ville, sélection, classement, membre, texte) : en grand dans la page (`PageTitle`), repris par la barre une fois défilé (`PageBar`). Utilitaire, réglage, détail, formulaire, feuille d'écriture comprise : dans la barre tout de suite (`PageBar(compact: true)`), le contenu commence en haut |
| Lien dans l'app | `MoreText` (un nom, une phrase et un chevron), `NavRow` ou `SmallAct` ; jamais de soulignement |
| Ticket | `TicketShape` : papier clair, contour fin, deux encoches (bon de la fiche, ticket du tampon). Pas d'aplat Miel : il reste à l'action principale |
| Pastille passive | `AttrChip(passive:)` : papier foncé, sans contour ; avec contour, elle mène quelque part |
| Action d'un écran de décision | `.actionFooter { }` : papier opaque, au-dessus de la barre et du clavier ; une principale, une seconde au plus. Côte à côte, les deux ont la hauteur de la plus haute. Sans action, il ne prend ni place ni toucher. Un message bref se pose au-dessus de lui |
| Formulaire | `Fault` dit ce qui manque, au champ en cause (`FaultMark`), et la page y va (`FaultScroll`) ; corriger l'efface. `FormSheet` prévient avant d'abandonner ce qui est écrit |
| Fermer | `CloseDisc`, la croix en haut à droite, pour une feuille courte ou une image. Un formulaire dit « Fermer » (le brouillon reste) ou « Annuler » (il se perd) en haut à gauche. Une décision à prendre garde « Annuler » sous son bouton |
| Feuille posée par une page | `.covering()` sur son contenu, `.covering(keeps:)` si un texte peut s'y perdre ; `FormSheet` le porte déjà. Les feuilles du routeur s'ouvrent par `show(…)`, jamais en écrivant `sheet`. Une demande retenue par un formulaire commencé se dit par-dessus la feuille (`HeldNotice`) ; sous un écran du système (alerte, partage, choix d'un fichier), elle attend qu'il soit parti |
| Avant la réponse du site | Rien ne se décale : la place est là dès la première image. Tant qu'on ne sait pas qui regarde, `maybeMember` garde celle du membre (rond de Moi, solde, « Journal ») d'après un seul oui ou non écrit sur l'iPhone ; jamais une initiale ni un montant |
| Côte à côte | `SideBySide` : en ligne, puis l'un sous l'autre dès les tailles d'accessibilité |
| Ouvert ou fermé | `OpenLine` : disque plein, ouvert ; à moitié, ferme bientôt ; barré, fermé ; anneau, à confirmer ; horloge, « Horaire enregistré » (hors ligne, `Cafe.stale` : l'horaire se dit, le présent ne s'affirme pas ; les comptes se taisent, par `Opens`). Cobalt et Tomate sur le papier, Miel et Crema sur le Cobalt |
| Très grand texte | La structure change, jamais la taille demandée : `Seg` passe à une vue par ligne et ne s'épingle plus, les pastilles d'Accueil s'empilent avec « Filtres » d'abord, `CafeRow` met la photo au-dessus du nom. Deux plafonds seulement : la barre du bas, comme une barre d'onglets du système, avec la loupe à l'appui long ; l'en-tête du panneau de la Carte (AX1), sinon un petit écran ne montre plus une rangée |

## Mascotte

Un grain de café bleu avec bras et jambes. On utilise les 30 poses du kit telles quelles. On ne change ni ses proportions, ni son trait, ni ses couleurs, et on n'invente pas de pose : une pose manquante se demande. Décorative, elle est ignorée des lecteurs d'écran et ne s'anime « en réussite » qu'après un vrai succès.

## Un mot, un objet

- **Sticker** : récompense gagnée ou échangée, à collectionner sur la planche.
- **Tampon** : preuve d'une visite confirmée sur place.
- **Timbre** : dessin d'une ville, façon poste. Le mot reste interne : le texte public dit « sticker » ou « tampon ».

## Inventaire

Tout est sous `public/brand/`, sauf mention contraire. La correspondance entre un dessin et sa fonction vit dans le code, pas ici.

| Assets | Dossier | Correspondance |
|---|---|---|
| Logos, W?, repères de carte, icône d'app | `logos/` | `scripts/brand-png.mjs` pour les PNG |
| Mascotte, 30 poses | `mascots/` | `src/components/Mascot.astro` |
| Mascotte animée | `motion/`, `public/motion/` | `src/styles/motion.css` |
| Stickers, 48 de base | `stickers/`, traductions dans `stickers/intl/` | `src/lib/stickers.ts` |
| Stickers de quartier | `stickers/quartiers/` et `stickers/` | `src/lib/stickers.ts` |
| Stickers des Éclaireurs, 8 | `stickers/eclaireurs/` | `src/lib/stickers.ts` |
| Stickers partenaires | `stickers/partenaires/` | `PARTNER_STICKERS` |
| Stickers premium, série du mois | `stickers/premium/`, originaux et lots en réserve dans `brand/originaux/` | `PREMIUM_STICKERS`, prix dans `src/domain/shop.ts` |
| Timbres de villes | `city-stamps/` | `src/lib/city-stamps.ts` |
| Tampons et identité | `stamps/`, `status/` | `src/lib/stamp-renderer.ts` |
| Carte illustrée de Liège | `maps/` | page de la ville |
| Icônes | `icons/` | `src/components/Icon.astro` |
| Ornements, annotations | `ornaments/`, `annotations/` | |
| Affiches QR à imprimer | `print/checkin-v2/` | `scripts/ops/qr-cafe.ts` |

- Café partenaire : un seul SVG signature, tiré d'un élément réel du lieu, pour l'offre, le bon et la planche. Le déposer tel quel dans `public/brand/stickers/partenaires/` et ajouter une ligne à `PARTNER_STICKERS` (`src/lib/stickers.ts`) ; sans ligne, l'offre ne promet pas de sticker. Le sticker s'acquiert au premier échange et ne se perd jamais. Pourcentages affichés via `offerText` : « −5% », sans espace.
## Recevoir un asset de ChatGPT

**Livrer** : une branche `assets/<nom>` avec une PR, ou le fichier donné à Quentin, qui le dépose dans une conversation avec Claude. Un lien de téléchargement ChatGPT expire : il ne compte pas comme livraison.

**Format** : SVG autonome (ni script, ni image ou police externe), sticker sur 512 × 512, fond transparent, couleurs de la palette, texte vectorisé. PNG seulement si le SVG est impossible.

1. **Contrôler** : l'archive ne contient que des images et du texte, dimensions, transparence réelle, couleurs, lisibilité à 48 px, accents.
2. **Comparer** avec l'existant et vérifier l'identifiant. Un dessin remplacé garde son identifiant ; un nouveau n'en réutilise jamais un.
3. **Montrer un aperçu** dans l'écran réel, avant et après, petit et grand.
4. **Intégrer tel quel**. Si une adaptation est indispensable, l'original va dans `brand/originaux/<date>-<nom>/` et l'adaptation est décrite dans la PR.
5. **Relier** l'identifiant dans le fichier de correspondance. Dessin remplacé : augmenter son `?v=`, sinon l'ancien reste 24 h.
6. **Vérifier** la planche, le ticket, le partage et, si concernés, iMessage et les widgets. Ces deux derniers demandent un nouveau build de l'app.

Un dessin déjà validé par Quentin s'intègre sans redemander. Un nouveau style, une nouvelle pose ou un changement du logo demande son accord. On ne redessine jamais sans demande.
