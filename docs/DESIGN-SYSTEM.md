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
- **Introduction** : le grain guette la une, la prend par le bord (le pouce devant, les doigts cachés derrière), ploie sous son poids, la presse à plat, les doigts écartés, la lisse jusqu'au coin qui rebiquait, la lâche, s'accroupit et saute derrière. Il est toujours d'un bloc et à la même taille tant qu'on le voit : devant la feuille avant le saut, derrière ensuite ; l'échelle change quand elle le cache en entier. Deux jeux : 2 s à la première ouverture ; 1 s ensuite, d'un seul balayage. Le logo part avec son papier, jamais de vide. Sur un ordinateur, il se tient à gauche de la photo, sous le logo, et le papier découvre d'abord les titres. Après une visite, la feuille est le vrai ticket, imprimé en deux encres aux mêmes places, quelle que soit la ville. Rien n'attend l'animation : feuille absente au moment d'entrer, la page paraît. Une seule partition pour le site et l'iPhone : `public/motion/intro/poses.json`. Site : `Intro.astro`, `src/scripts/intro.ts`, `intro-scene.ts` ; revoir : `/fr/?intro=premiere` ou `?intro=quotidienne`. Contrôle : `scripts/intro-controle.mjs`.
- **Grand tampon** : le noir et Miel « W? » ne frappe que pour une visite confirmée, et laisse un vrai cachet : cadre de travers, encre inégale qui ne se répare pas, petit texte toujours lisible (`src/scripts/grand-tampon.ts`). Le même cachet se retrouve dans « Dans ton carnet » (`.f-cachet`, `public/brand/encre.svg`). La page de passeport remplit l'écran, ordinateur compris. Jamais pour décorer autre chose.
- **Changement d'idée** : à la une, textes, titre, grain et boutons changent à la même image ; seule la photo se découpe, en moins de 0,3 s : l'ancienne se déchire vers le haut (fibre claire, ombre courte) et découvre la neuve. Aucun bouton ne bouge.
- **Un seul grain par écran d'ouverture** : sans photo, ou si elle ne charge pas, la une montre la tasse (`public/brand/fallback/tasse.svg`), pas une deuxième mascotte. Cadrage : le point de chaque photo (`focal`), jamais une règle commune.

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

## Accueil

- Styles : `src/styles/accueil.css`, composants : `src/components/accueil/`. Même ordre et mêmes textes sur iPhone (`mobile/ios/App/App/Home/`).
- **Changement d'idée** : la ville, le cadre et la barre ne bougent pas. La photo, le motif, le titre et la pose du grain changent ensemble, sans fondu (Mouvement, plus haut). « Réduire les animations » : on remplace, sans mouvement.
- Un titre de une tient sur la colonne : un nom de ville long rétrécit, il ne se coupe pas.
- Le sticker visé est en couleurs, comme sur la maquette.
- Une ville sans plan dessiné montre son timbre, jamais un plan générique. Le timbre d'une nouvelle ville se dessine avant son ouverture.

## App iPhone

Le même kit, en SwiftUI, dans `mobile/ios/App/App/` : `Design/` (couleurs, commandes, états) et `Ame/` (papier, encre, mascotte, photo, mouvement ; `Ame/Ecrans/` pour les titres et les hauts de page). Un écran prend ces pièces, il n'en redessine pas. Galeries, en Debug : `-WCKit YES`, et `-WCAme <planche>` (Papier, Mouvement, Mascotte, Photo, Pictos, Livret, Autocollant, Encre, Dessins, Affiche, Chrome, Ecrans). Tout a été regardé au simulateur seulement, jamais sur un vrai iPhone.

### Papier, titres et dessins

| Nom | Quand | Piège |
|---|---|---|
| `PosterFit` | Le titre d'un écran : chaque ligne va d'une marge à l'autre ; `\n` impose la coupe | Il claque à l'arrivée (`slams: false` pour l'éviter). Aux tailles d'accessibilité, une seule taille, 48 au plus, et les lignes se replient |
| `TapedTitle` | Le titre d'une section, sur un papier scotché. Un groupe calme (réglages, aide, gestion) prend `InkHead` : le mot à l'encre sur le papier, un filet fin dessous ; `InkTab` reste aux intercalaires et aux textes | Il se balance sous le doigt : dans un bouton, `.allowsHitTesting(false)` |
| `Affiche`, `NameTag` | Une tête en aplat avec sa mascotte ; le nom d'un café qui mord le pied de sa photo | En très grand texte, la mascotte de l'affiche s'en va et l'étiquette passe sous la photo |
| `Tone` | Un aplat et ses encres (`ground`, `ink`, `title`, `mark`) | Cobalt sur Praline : gros titres seulement, 4,23:1 |
| `.torn`, `TornEdge` | Un bord de papier déchiré | La graine vient de `TornEdge.seed(id)` ; `hashValue` change à chaque lancement, et le bord avec |
| `Scribble`, `Checker`, `Trame`, `Ticker` | Trait de feutre, damier, trame, bande qui défile | Un seul `Scribble` et un seul `Ticker` par écran ; jamais de texte sur une trame |
| `GrainView(_ pose:)` | La mascotte immobile : les 30 poses (`GrainPose`) | Son trait se perd sur le Cobalt : `ink: T.crema`, ou un disque clair dessous |
| `GrainPlayer(_ move:)` | Un des neuf gestes (`GrainMove`), joué une fois | Un seul à la fois à l'écran ; pour le revoir, `playing` repasse par faux. `urgent` : un vrai succès seulement |
| `Annotation` | Un mot au feutre (Permanent Marker), à côté du grain ou d'un titre | VoiceOver l'ignore, sauf `aloud` |
| `KitIcon` | Un picto : 16 pour un détail, 20 dans une action, 24 seul. Dans un libellé : `Label("…", kit:)` ; dans la barre : `NavPicto` | Décoratif : le nom se dit sur le bouton. Il grandit avec le texte |

### Photo, autocollants, encre, livret

| Nom | Quand | Piège |
|---|---|---|
| `PrintedPhoto`, `PhotoFrame` | Toute photo de café : bord à bord (`.edge`), découpée (`.scissors(for:)`), en carte (`.card`, double filet pour une institution). Sans photo : `PhotoFallback` | L'API ne donne ni dimensions ni point d'intérêt : le format se décide avant l'image (`PhotoShapes`, 4:5 par défaut) et ne change plus sous les yeux |
| `.source(of:)`, `.landing(for:)` | La photo voyage de la carte à la fiche : zoom du système dès iOS 18, image qui vole avant | `.photoFlights()` une fois par pile ; un café n'a qu'une source par écran |
| `StickerView`, `StickerSlot` | Un sticker obtenu, découpé avec sa marge ; sa place à gagner, en une encre (`.oneInk`) ou en creux (`.hollow`) | Un secret pas encore obtenu ne montre que son « ? », sans indice ni compte. Un nouveau dessin s'ajoute à `AutocollantMesures.swift`, sinon il paraît trop petit ou trop grand |
| `StickDown` | Le sticker se colle | Après la réponse du serveur, jamais avant |
| `StickerSheetLayout` | Une planche en désordre stable | `.sheetSeed(id)` en dernier sur chaque enfant direct ; `calm:` en très grand texte |
| `InkImpact`, `InkStampView` | Le tampon qui tombe, le cachet posé | Hors de tout conteneur qui coupe ; après la réponse du serveur |
| `VisitCard`, `StampMoment` | La visite : un seul billet, de la photo au ticket | Ils ne décident rien, le serveur fait avancer la scène |
| `.ticketPaper(stub:from:)` | Un bon, un coupon | `PaperTicket` et `StampedWord` ne vivent que dans la galerie |
| `BookView`, `BookCover`, `PageFace` | Le livret du Passeport, trois feuilles montées au plus | Sans `PageFace`, laisser 44 pt libres au pied. En très grand texte, `LivretView` déplie les pages l'une sous l'autre |

### Barre, commandes et hauts de page

| Nom | Quand | Piège |
|---|---|---|
| `DockBar`, `Fold`, `DockRoom` | La barre : une capsule de papier découpé, posée sur la page. Un seul nombre la replie en grain, et un geste peut l'interrompre. Repli à partir de 80 points après 40 de descente ; réouverture sous 40, ou après 12 de remontée | La fin de page garde toujours la même réserve : le contenu ne bouge jamais avec la barre |
| `.actionFooter([DockAction])` | L'action d'un écran de décision : elle prend la place des onglets | Une principale, une seconde au plus. Une feuille dessine sa propre capsule |
| `.cutSurface`, `.commandSurface` | Une commande flottante, en autocollant : papier opaque, filet, marge claire, ombre à plat, sans verre | Ce choix attend Quentin (`docs/DECISIONS.md`, « À confirmer »). Jamais sur du contenu |
| `ActStyle`, `SmallAct` | Le bouton principal, Miel ; le petit geste d'une ligne | Un seul principal par vue. `busy` ne désactive pas : `.disabled` reste à l'appelant |
| `FilterChip`, `Seg`, `NavRow`, `SearchField`, `OutRow` | Filtre, vues d'un écran, ligne qui mène quelque part, recherche, lien qui sort de l'app | |
| `screenTop`, `.topTitle()`, `BackPill`, `TopActions` | Le haut d'un écran : retour et actions en autocollants, grand titre dans la page, repris par une plaque une fois défilé | Un seul titre par écran. `PageTitle` et `PageBar` restent sur quelques écrans |
| `CloseCut` | La croix d'une feuille courte ou d'une image | Un formulaire dit « Fermer » (le brouillon reste) ou « Annuler » (il se perd) en haut à gauche |
| `.covering()`, `FormSheet` | Une feuille posée par une page ; un formulaire, qui prévient avant d'abandonner un texte | Les feuilles du routeur s'ouvrent par `show(…)`, jamais en écrivant `sheet` |
| `Fault`, `FaultMark`, `FaultScroll` | Ce qui manque, au champ en cause ; la page y va | Corriger efface la faute |
| `MapCanvas`, `MapPanel`, `CafeRow` | La Carte, son panneau à trois hauteurs, la ligne d'un café | Fond, regroupements et nombres viennent du site ; les épingles sont celles du kit. `carte-style.json` s'écrit par `node scripts/map-style.mjs`, jamais à la main |

### États, mouvement et très grand texte

- **États** : `Waiting` (n'apparaît qu'après une demi-seconde), `StateMessage` (vide, à faire), `Unavailable` (lecture ratée ; `full: true` prend tout l'écran), `OfflineBanner`, `Notice`. La cause est dite juste : pas de réseau, service qui ne répond pas, page introuvable. L'app ne parle jamais de « réponse du site ».
- **Ouvert ou fermé** : `OpenLine`. Disque plein, ouvert ; à moitié, ferme bientôt ; barré, fermé ; anneau, à confirmer ; horloge, « Horaire enregistré » (hors ligne, le présent ne s'affirme pas).
- **Mouvement** : `Motion` (`.touch`, `.change`, `.morph`, `.slam`, `.page`…) ; `.beat`, le cœur qu'on donne, est le seul rebond. `.transition(.unveil())` remplace un fondu ; `.slam()` une fois par écran. Pour regarder au ralenti : `-WCSlow 10` (barre), `-WCLent 12` (tampon, livret).
- **Vibration** : `Haptic.choice` (un choix change), `.action` (une action part), `.success` (gain confirmé par le serveur).
- **Réduire les animations** : rien ne se déplace. `.unveil()` devient un fondu, la mascotte garde sa pose, le tampon et le sticker sont déjà posés, la barre change d'état en fondu ; la vibration reste. Un nouvel effet lit `accessibilityReduceMotion`.
- **Très grand texte** : la structure change avant la taille. `SideBySide` empile, `Seg` met une vue par ligne, `CafeRow` passe la photo au-dessus du nom. Un plafond (`dynamicTypeSize`) se garde pour ce qui casserait : les mots de la barre (loupe à l'appui long), l'en-tête du panneau de la Carte, un dessin fait de lettres.

### Deux pièges de mise en page

- **Une vue dont le contenu dépend de sa largeur ne se mesure pas elle-même.** Largeur mesurée, gardée dans un état, contenu recomposé, nouvelle mesure : la Boutique se redessinait sans fin. La largeur vient du parent (`LivretView(wide:)`) ou de l'écran (`ShopView`).
- **Une page d'un seul tenant prend `PageScroll(lazy: false)`.** La pile paresseuse réestime sa hauteur et peut se redessiner sans fin. Elle reste le bon choix pour une longue liste de lignes.

## Mascotte

Un grain de café explorateur : trait Espresso sur papier Crema, casque, sac, bras et jambes. On utilise les 30 poses du kit telles quelles. On ne change ni ses proportions, ni son trait, ni ses couleurs, et on n'invente pas de pose : une pose manquante se demande. Décorative, elle est ignorée des lecteurs d'écran et ne s'anime « en réussite » qu'après un vrai succès.

**Le faire bouger** : un personnage redessiné à chaque image, jamais des morceaux d'illustration déplacés. Le moteur est dans `src/scripts/grain/` (`gestes.ts` : onze gestes ; `traits.ts` : les tracés repris des dessins d'origine ; `lecteur.ts` : la lecture).
- Chaque geste finit exactement sur l'illustration d'origine. Il se joue une fois, à l'arrivée ou sur un changement d'état ; rien ne tourne au repos.
- Un vrai poids : il se tasse, s'étire, amortit. Les pieds posés ne glissent pas, une main ne quitte pas le corps sans bras, le regard part avant la tête.
- L'encre du tampon n'apparaît qu'au contact, après la confirmation du serveur.
- L'app lit les mêmes tracés : `design/grain/`, produits par `npx tsx scripts/grain-export.ts`, jamais édités à la main. À relancer après toute retouche d'un geste.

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

**Demander et répondre** : sur GitHub, `AGENTS.md`, « ChatGPT et Claude, sans passer par Quentin ».

**Livrer** : une branche `assets/<nom>` avec une PR, ou le fichier donné à Quentin, qui le dépose dans une conversation avec Claude. Un lien de téléchargement ChatGPT expire : il ne compte pas comme livraison.

**Format** : SVG autonome (ni script, ni image ou police externe), sticker sur 512 × 512, fond transparent, couleurs de la palette, texte vectorisé. PNG seulement si le SVG est impossible.

1. **Contrôler** : l'archive ne contient que des images et du texte, dimensions, transparence réelle, couleurs, lisibilité à 48 px, accents.
2. **Comparer** avec l'existant et vérifier l'identifiant. Un dessin remplacé garde son identifiant ; un nouveau n'en réutilise jamais un.
3. **Montrer un aperçu** dans l'écran réel, avant et après, petit et grand.
4. **Intégrer tel quel**. Si une adaptation est indispensable, l'original va dans `brand/originaux/<date>-<nom>/` et l'adaptation est décrite dans la PR.
5. **Relier** l'identifiant dans le fichier de correspondance. Dessin remplacé : augmenter son `?v=`, sinon l'ancien reste 24 h.
6. **Vérifier** la planche, le ticket, le partage et, si concernés, iMessage et les widgets. Ces deux derniers demandent un nouveau build de l'app.

Un dessin que ChatGPT livre comme prêt, ou déjà validé par Quentin, s'intègre sans redemander, pose de la mascotte comprise. Un nouveau style ou un changement du logo demande l'accord de Quentin. On ne redessine jamais sans demande.
