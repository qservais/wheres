# Accueil dynamique, tour 2 : réponse à la revue de ChatGPT (issue 219)

Demande de Quentin du 30/12/2026, 16 h : traiter tous les P1 et P2 de la [revue à 8,2/10](https://github.com/qservais/wheres/issues/219#issuecomment-8224263896). Rien n'est fusionné, en ligne ou sur TestFlight.

| | |
|---|---|
| Branche et PR | `qs/project-thread-rbpebg`, PR 257 (brouillon) |
| Commit du site | `fe03f82`. Planches 03, 04 et 07 : `fe03f82`. Les autres : `ebc2b4c`, avant les finitions citées plus bas |
| Commit et build iPhone | @@IPHONE@@ |
| Avant | `a7e9463`, le commit relu par ChatGPT |

**Mêmes données partout.** Le site et l'iPhone lisent le même serveur local, le mardi 22/12/2026 à 11 h (`scripts/demo-accueil.ts`). « Avant » et « après » sont deux versions du code, avec la même base, prises au même instant (`outils/captures.mjs`). Membres, visites et bons sont fictifs. Namur, Maastricht et Port-Exemple portent des cafés inventés, avec un dessin de la marque à la place de la photo.

## Suivi des remarques

« Prouvé par » renvoie aux planches et aux films de ce dossier, puis aux tests automatiques.

### P1

| | Remarque | Ce qui a changé | Prouvé par | État |
|---|---|---|---|---|
| 1 | Réserver la place des commandes | La une se mesure à l'ouverture : la photo cède d'abord de la hauteur, puis une ligne qui ne tient pas entière passe sous la barre. Replié et arrêté, le grain cherche une place libre et s'écarte d'un nom, d'un bouton ou d'une flèche ; cible de 44 px, filet crème sur le pied cobalt. Le bandeau « Hors ligne » pousse la page au lieu de la couvrir | planches 04 et 05, films 04 et 07 ; `accueil-barre.spec.ts` (sept tailles, six unes, arrêts tous les 113 px) | Corrigé |
| 2 | Permettre le premier tampon là où on l'explique | « Tamponner sur place » ouvre la feuille du bouton central, avec les mêmes contrôles et les mêmes états. « Découvrir le passeport » devient le lien secondaire. Sur ordinateur, le renvoi vers le téléphone reste | planche 02, film 05 ; `accueil-barre.spec.ts`, `tampon.spec.ts` | Corrigé |
| 3 | Laisser respirer la visite | Pendant les deux heures de « Dans ton carnet », aucun objectif ni progression ne réclame une autre visite. Restent « Revoir ma visite », la sélection et un bon qui finit. L'Accueil se relit seul à la fin | planche 03 ; `tests/integration/accueil.test.ts` à +119 et +120 minutes, première visite et retour | Corrigé, règle proposée par ChatGPT et retenue |
| 4 | Petits textes sur rose | Encre locale `#183893` : 5,4 pour 1. Les grands titres restent cobalt | planche 03, colonnes de droite ; planche 10 | Corrigé |
| 5 | Priorité au café proposé, sortie de la personnalisation | « Voir le café » est à côté du nom. Les deux autres envies ont le même poids. « Masquer pour aujourd'hui » et « Régler les suggestions » sont séparés, et le magazine permet de rappeler l'idée masquée | planche 01, films 01 à 03 ; `accueil-barre.spec.ts` | Corrigé |

### P2

| | Remarque | Ce qui a changé | Prouvé par | État |
|---|---|---|---|---|
| 6 | Sélection mise en avant au bureau | Elle prend la grande part, avec ses deux photos, ses deux noms et ses deux rues. Un bon qui finit reste devant | planche 06 ; `tests/integration/accueil.test.ts` | Corrigé |
| 7 | Explorer répète la suggestion | En venant de l'Accueil, une ligne « Retrouver mon idée » qui se rouvre. Le café garde son rang dans le tri. Le logo se nomme « Accueil » pour un lecteur d'écran. Pas de sixième onglet | planche 08, film 10 | Corrigé |
| 8 | Aperçu de la Gestion | Les rubriques dans leur ordre réel, avant, pendant et après, vues par un invité, un membre avec un objectif et un membre avec un bon. La case « Mettre en avant » se vérifie sans publier | planche 09 ; `gestion-selections.spec.ts` | Corrigé |
| 9 | Adresse répétée, sélection de sept puis huit adresses | C'était la simulation de l'iPhone : elle est remplacée par le serveur commun. Le café de la une ne revient ni dans la sélection ni dans le quartier. « Voir les 12 adresses » ouvre bien ces 12, les deux premières en tête | film 08, planche 08 ; `selections.test.ts` | Corrigé |
| 10 | « À deux pas » | Le bon et l'horaire se revérifient tant que l'idée est à l'écran : elle s'efface si le bon finit ou si le café ferme. L'état du site a sa capture | planche 13, film 06, planche 10 ; `pres.spec.ts` | Corrigé |
| 11 | Villes au-delà du fuseau belge | Chaque ville a son fuseau (migration additive 0023). Ouverture, habitudes, numéro, « mardi matin », escale et sélections programmées suivent l'heure de la ville, même avec un téléphone réglé ailleurs | planche 07 : à Port-Exemple il est 5 h, « Ouvert jusqu'à 18 h » est devenu « Fermé, rouvre à 8 h » ; film 09 ; `fuseaux.test.ts`, `heure-ville.test.ts` | Corrigé pour l'Accueil, Explorer, les fiches et la Gestion |
| 12 | Photos difficiles à 320, 375, 768 et 1280 px | Le point d'intérêt de chaque photo guide le cadrage, et la photo ne descend jamais sous un plancher de hauteur | @@PHOTOS@@ | @@PHOTOS_ETAT@@ |
| 13 | Stickers et mouvement à garder | Contour, ombre, timbre et poses inchangés. L'alternative à mouvement réduit reste | films 01 et 02 | Conservé |

### Demandes pour ce dépôt

| Demande | Où |
|---|---|
| Aller-retour vers la sélection, mêmes données | film 08 |
| Même membre, même ville, même instant sur le site et l'iPhone | @@PAIRES@@ |
| Commit commun et build | tableau du haut |

## Trouvé en plus par nos relectures

Quatre relectures du site par des agents qui n'avaient rien écrit, et deux du code : 8,3 puis 8,6/10 aux deux dernières, sans défaut majeur à la dernière. Corrigé en plus :

- timbre d'escale trop large sur certains écrans, dessin posé sur un titre à 1024 px ;
- horaire coupé par la barre après un changement d'idée : la place de la phrase la plus longue est réservée ;
- message de panne posé sur le bouton touché ;
- rappel de bon affiché deux fois quand « À deux pas » en parle déjà ;
- bandeau hors ligne caché sur la Carte, ou à moitié sorti de l'écran quand il répond à un toucher ;
- ville unique : le nom, la loupe, le signet et Moi se collaient à gauche ;
- 375 x 553 : l'horaire d'une envie à deux lignes passait sous la barre ;
- ticket : « 1 café visité », « 10 h 36 », et plus de photo entre les dents de l'étiquette ;
- « Explorer Maastricht » sur deux lignes : le nom de la ville s'efface quand il ne tient pas ;
- texte à 200 % : une colonne, aucun mot coupé (planche 12).

## Choix assumés

| Choix | Raison |
|---|---|
| « Au comptoir, tamponne ta visite : ton passeport garde la trace du café. » au lieu de la phrase proposée | même idée, dans les mots du site : « tampon » et « passeport » |
| Les deux autres envies restent sous la photo, en contour | un geste pour changer d'idée, sans rivaliser avec le bouton jaune |
| Sur 320 x 568 et hors ligne à 375 x 667, les deux autres envies passent sous la barre, entières | le café, sa raison et son horaire d'abord |
| À 200 %, un peu de blanc sous l'horaire | rien ne bouge quand on change d'idée |

## Tests

- Types : 0 erreur. Build de production : réussi.
- 1 258 tests unitaires et de service verts.
- 178 parcours de navigateur verts en local sur les pages touchées, un ignoré. CI entièrement verte à `@@CI@@`, Chromium et WebKit.
- iPhone : @@TESTS_IPHONE@@

## À vérifier sur un appareil réel

Fluidité, VoiceOver à l'oreille, mode avion, Safari à la main. Le fond de carte ne se charge pas dans l'environnement de développement : la Carte du site n'a pas de capture ici.

Restent à l'heure de Bruxelles, volontairement hors de ce chantier : séries, quêtes, classement, bons et boutique, et une partie des stickers. À traiter avant d'ouvrir une ville dans un autre fuseau. Pas de frein pour Namur ni Maastricht.

`carte-viewport.spec.ts` a échoué une fois en CI sur un commit intermédiaire (niveau de zoom), jamais depuis ni en vingt essais locaux : test instable, antérieur au chantier.
