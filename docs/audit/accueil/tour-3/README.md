# Accueil dynamique, tour 3 : l'introduction et la réponse à la revue à 8,7/10 (issue 219)

Demande de Quentin du 31/12/2026, 7 h 51 : intégrer la piste C « Le grain colle la une » sur l'iPhone et sur le site, corriger les remarques de la revue, puis rendre un dossier à relire. À 8 h 21, il y ajoute l'Atelier du grain : une vraie animation de personnage pour la mascotte, à partir d'un ZIP de propositions à dépasser. Rien n'est fusionné, en ligne ou sur TestFlight.

| | |
|---|---|
| Branche et PR | `qs/project-thread-rbpebg`, PR 257 (brouillon) |
| Commit du site | `d97acc2` |
| Commit et build iPhone | `a437a19`, version 1.0.0, build 1, simulateur. `claude/accueil-iphone-219`, PR 261 (brouillon). Aucun build distribué |
| Dossier iPhone | [suivi, 6 planches et 43 films](https://github.com/qservais/wheres/blob/63ea519/docs/audit/accueil/iphone/tour-4/README.md) ; Explorer, sélections et très grand texte dans le [dossier précédent](https://github.com/qservais/wheres/blob/63ea519/docs/audit/accueil/iphone/tour-3/README.md) |
| Avant | `0a5f19e`, le commit relu au tour 2 |

**Mêmes données partout** : serveur local, mardi 22/12/2026 à 11 h (`scripts/demo-accueil.ts`). Membres, visites et bons sont fictifs. Les cafés de Liège ont leurs vraies photos ; Namur, Maastricht et Port-Exemple portent des cafés inventés, avec une affiche de sticker à la place de la photo. L'« avant » a été refait avec ces mêmes photos.

**Films de l'introduction, du tampon et du changement d'idée (01 et 03)** : la vraie page, avec son vrai contenu, filmée image par image. Chaque film passe d'abord à la vitesse réelle, puis quatre fois plus lentement.

## 1. L'introduction

| Demande | Ce qui se passe maintenant | Voir |
|---|---|---|
| Raccord entre la grande mascotte et sa place | Le grand grain lève les bras, attrape la photo qui tombe, la descend à pleines mains, la plaque et la lisse. Puis il se tasse, saute et passe entier derrière son bas. Il en ressort à sa taille finale, par le même bord, pendant que la feuille se déchire. Son corps est derrière la feuille, ses gants devant tant qu'ils la tiennent. Aucun bouton ne lui coupe plus la tête ; la photo ne passe jamais sur son visage | planches 01 et 02 ; `intro-quotidienne-a-la-une.mp4`, `intro-premiere-a-la-une.mp4` |
| Deux encres | La photo du café arrive en deux encres, puis prend ses couleurs quand le papier se retire | planche 01 |
| Ni flash blanc, ni bouton qui bouge | La vraie page est dessous, immobile, dès la première image. Aucun élément n'est recopié | `intro.spec.ts` |
| Durées | Première ouverture : 2 s. Une fois par jour ensuite : 1,0 s | `intro.test.ts`, `intro.spec.ts` |
| Pas de rejeu | Ni au retour d'arrière-plan, ni en changeant de page, ni par un lien direct, ni au rechargement | `intro.spec.ts` |
| Interruptible | Un toucher, une touche ou un défilement l'arrête aussitôt, et ce toucher n'ouvre rien | `intro.spec.ts` |
| Mouvement réduit, lecteur d'écran | Pas d'introduction, la page est là. La scène est cachée au lecteur d'écran | `intro.spec.ts` |
| Pas de ralentissement | La page se charge pendant la scène. Si le dessin tarde, l'introduction est abandonnée | `intro.spec.ts` |
| Vrai contenu | « Comme d'hab ? », « À la une », « Dans ton carnet » après une visite, ville nouvelle, ordinateur | six films `intro-*.mp4` |

**La piste B, pour le tampon.** Une visite confirmée sur place frappe la page du passeport : grand tampon, encre irrégulière, nom, ville et heure du café, vibration au contact. Le ticket est déjà posé et écrit en entier dessous quand la page se lève. Rejouée jamais, passée d'un toucher (planche 08, `tampon-visite-confirmee.mp4`).

## 2. Corrections de la revue

| | Remarque | Ce qui a changé | Voir |
|---|---|---|---|
| P1 | Explorer iPhone : ville active et changement | La ville active est écrite au-dessus du nombre de cafés, avec son pays, et se change d'un toucher. Recherche, filtres et cadrage sont gardés par ville ; les horaires suivent l'heure de la ville | [planche](https://github.com/qservais/wheres/blob/63ea519/docs/audit/accueil/iphone/tour-3/01-avant-apres.jpg), [film](https://github.com/qservais/wheres/blob/63ea519/docs/audit/accueil/iphone/tour-3/films/explorer-changement-de-ville.mp4) |
| P1 | Très grand texte, hors ligne : bouton coupé | Le bouton passe sous le nom, entier. L'avis « Hors ligne » tient sur une ligne | [planche](https://github.com/qservais/wheres/blob/63ea519/docs/audit/accueil/iphone/tour-3/01-avant-apres.jpg) |
| P1 | Sélections : contenu sous la barre | iPhone : une bande de papier s'arrête au-dessus de la barre, la dernière ligne reste lisible en bas de page. Site : aucune ligne coupée à l'arrêt | [planche iPhone](https://github.com/qservais/wheres/blob/63ea519/docs/audit/accueil/iphone/tour-3/01-avant-apres.jpg), [film](https://github.com/qservais/wheres/blob/63ea519/docs/audit/accueil/iphone/tour-3/films/selection-390.mp4) ; planche 06 |
| P2 | Changement d'idée | Titre, nom, raison, heure et boutons changent à la même image. Seule la photo se déchire, en 0,28 s | films 01 à 03 |
| P2 | Sélections éditoriales | Une phrase par sélection et un mot par café, écrits par la rédaction ; sinon une phrase tirée du thème, jamais inventée sur le café | planche 06, film 08 |
| P2 | Doubles mascottes sans photo | Une tasse prend la place du second grain dans la photo absente. Les villes de démonstration ont des affiches sans mascotte | planche 05 |
| P2 | Cadrage photo par photo | Chaque photo a son point d'intérêt, réglable seul. Exemple : l'enseigne peinte de Coffee Club, entière | planches 03 et 04 |
| P2 | Pointillés autour de la barre | Plus aucun bout visible autour de la barre, ouverte ou repliée | [film](https://github.com/qservais/wheres/blob/63ea519/docs/audit/accueil/iphone/tour-4/films/barre-390.mp4), [petit iPhone](https://github.com/qservais/wheres/blob/63ea519/docs/audit/accueil/iphone/tour-4/films/barre-petit.mp4) |

## 3. Copie du jour sur l'iPhone

L'app garde la suggestion du jour pour s'ouvrir sans écran vide.

- **Dedans** : la ville, le jour, le café proposé et sa phrase (« Ton café du mardi »), avec une empreinte chiffrée du compte pour savoir à qui elle est. Ni prénom, ni position, ni bon, ni boisson, ni visite. Le fichier est illisible quand le téléphone est verrouillé. Une ancienne copie avec un prénom est effacée.
- **Effacée** le lendemain, à la déconnexion et au changement de compte. **Ignorée** dans une autre ville. Les mêmes règles valent hors ligne.
- Prouvé par les tests Swift (`mobile/ios/tests/ville-test.swift`), pas par un film.

## 4. Trouvé en plus par les relectures

- « À deux pas » passait par une image vide et un cadre gris : la page d'avant se déchire maintenant par-dessus la nouvelle, déjà en place (planche 09, film 06).
- Le ticket faisait défiler la page après le tampon : il attend dessous.
- Hors ligne, la photo grandissait sous les yeux : elle ne peut plus que céder.
- Sur un petit écran, l'horaire de l'idée passait sous la barre : corrigé, testé à 375 x 553.
- Sur ordinateur, on ne savait plus de quel café parlait la colonne de gauche : son nom y est, dans les caractères des titres.
- « 1 sur 37 » et le cachet de « Dans ton carnet » : même encre et même bord que le tampon reçu.
- Toutes les pages du site arrivaient avec un fondu bref : elles glissent maintenant sans fondu (160 ms).
- Sur les listes au téléphone, une bande Crema protège la barre : plus de ligne coupée derrière elle.
- Autour de la barre, ni liseré de couleur ni bout de pointillé, vérifié sur cinq tailles d'écran et trois comptes.
- Dans une ville nouvelle, le même grain (celui qui lit sa carte) sert avant et après la photo.
- Un nom court sur deux lignes laissait un cachet à moitié vide : il s'écrit sur une ligne.
- Changer de ville remplaçait la page d'un coup : la page d'avant se déchire par-dessus la neuve (film 09).
- La déchirure découvrait un instant une place vide avant les pieds du petit grain : il est déjà sous la feuille.
- « À deux pas » : la barre de la ville change de couleur au moment où la déchirure l'atteint.
- La barre du bas se replie en un seul objet : l'encre part du centre, couvre les onglets et devient le grain, sans fondu.
- Le cachet de « Dans ton carnet » avait perdu ses manques d'encre : ils sont revenus.
- L'étiquette « À la une » se colle après l'introduction, plus pendant.
- « On change ? » et « Cap sur ailleurs » avaient deux tailles de lettres dans un même titre : une seule maintenant.
- Page lente à charger, petit écran : la photo était mesurée pendant qu'elle se posait, et l'horaire de l'idée suivante passait sous la barre. Corrigé, vérifié quinze fois sous charge.
- Hors ligne, un message Cobalt sur Cobalt ne se lisait pas : il est en Espresso.
- Le « W? » du grand tampon est au centre de sa plaque.

## 5. L'Atelier du grain

**Le problème.** Les anciens gestes étaient des dessins découpés que l'on déplaçait. Ils sont remplacés par un personnage redessiné à chaque image : corps, chapeau, regard, bras, mains, sac et appuis bougent chacun à leur rythme.

**Onze gestes, plus celui de l'introduction** (il attrape la photo, la plaque et la lisse ; une version de côté pour l'ordinateur) : photographe, tampon, marche, fête, horizon, carte, « Comme d'hab ? », gorgée, salut, bonjour, attente. Un douzième dessin, le grain du menu, pivote en 325 ms dans un cercle et une zone tactile qui ne bougent pas.

- Chaque geste finit exactement sur l'illustration d'origine, qui reste la référence.
- Le photographe : la couleur n'arrive qu'au déclic. Le tampon : l'encre n'apparaît qu'au contact, après la confirmation du serveur ; jamais sur un refus, une erreur, une attente ou hors ligne.
- Un geste se joue une fois, à l'arrivée ou quand l'idée change. Rien ne tourne au repos. Avec « Réduire les animations », le dessin final est posé.
- Les mêmes dessins servent au site et à l'app (`design/grain/`, produits par `scripts/grain-export.ts`).

**Voir** : planche 10 (avant, ZIP, maintenant, à l'instant fort de chaque geste) ; `grain-onze-gestes-avant-kit-apres.mp4`, `grain-photo-avant-kit-apres.mp4`, `grain-stamp-avant-kit-apres.mp4` (vitesse réelle puis ralenti, à 144, 96 et 64 points) ; `grain-du-menu.mp4`.

**Les propositions du ZIP, comparées sur le site** (Chromium, même page) :

| | SVG du ZIP | Lottie du ZIP | Notre rendu |
|---|---|---|---|
| Trait final commun avec l'illustration d'origine | 9 à 34 % | mêmes dessins | 87 à 96 % |
| Poids compressé | 89 Ko (photo), 69 Ko (tampon) | 100 Ko et 80 Ko, plus 47 Ko de lecteur | 40 à 45 Ko pour les onze gestes |
| Éléments dans la page | 889 à 2 782 | 170 à 645 | 23 à 45 |
| Calcul médian par image | environ 0,1 ms | 0 à 0,4 ms | 0,4 à 0,8 ms |

Le ZIP demande un peu moins de calcul ; notre rendu est bien plus fidèle, plus léger, et n'ajoute aucune dépendance. Le ZIP a servi pour le rythme et les intentions ; aucun dessin n'en est repris, ni de LottieFiles. Il n'avait pas de version de « Comme d'hab ? ».

**Sur l'iPhone** : l'app redessine les mêmes données en natif, sans WebView, vidéo ni bibliothèque. Temps pour dessiner une image, mesuré sur le processeur du Mac, hors de l'app. Il compare les solutions entre elles, ce n'est pas la fluidité d'un iPhone.

| Médiane par image | Notre dessin | Scène Swift du ZIP | Courbes Lottie du ZIP |
|---|---|---|---|
| Photo | 0,40 ms | 0,67 ms | 0,77 ms |
| Tampon | 0,39 ms | 0,71 ms | 0,85 ms |

Les courbes Lottie passent par un petit lecteur écrit pour l'essai, pas par la vraie bibliothèque. iOS n'anime pas les SVG sans page web. Voir la [planche](https://github.com/qservais/wheres/blob/63ea519/docs/audit/accueil/iphone/tour-4/06-svg-lottie-natif.jpg) et le [film avant, après](https://github.com/qservais/wheres/blob/63ea519/docs/audit/accueil/iphone/tour-4/films/gestes-avant-apres.mp4).

## 6. Avis indépendants

Chaque relecture visuelle a été faite par un agent neuf, qui n'avait rien corrigé. Le cinquième avait lu les notes précédentes dans ce fichier ; les suivants ne les ont pas eues.

| Relecture du site | Note |
|---|---|
| 1 | 7 |
| 2 | 8,7 |
| 3 | 8,9 (introduction 8,7 ; tampon 9,1) |
| 4 | 8,9 (introduction 9,2 ; téléphone 9,1 ; tampon 8,7 ; ordinateur 8,5) |
| 5 | 8,6 (introduction 8,8 ; tampon 8,7 ; téléphone 8,7 ; ordinateur 8,3 ; mouvements 8,4) |
| 6 | 8,5 (introduction 8,8 ; tampon 8,7 ; téléphone 8,6 ; ordinateur 7,9 ; mouvements 8,7) |
| 7, avec les vraies photos | 8,6 (introduction 8,8 ; tampon 9,0 ; téléphone 8,5 ; ordinateur 8,0 ; mouvements 8,5) |
| 8, première avec les nouveaux gestes | 7,3 (introduction 7 ; mascotte 6,5 ; tampon 8,5 ; téléphone 7,5 ; ordinateur 7 ; transitions 7) |
| 9 | 7,8 (introduction 8,2 ; mascotte 7,5 ; tampon 8,5 ; téléphone 8,2 ; ordinateur 7,2 ; transitions 7,3) |
| 10 | 8,4 (introduction 8,7 ; mascotte 8,0 ; tampon 8,4 ; téléphone 8,7 ; ordinateur 8,0 ; transitions 8,6) |
| 11, sur les planches et les films de ce dossier | 8,0 (introduction 8,5 ; mascotte 8 ; tampon 8,5 ; téléphone 8 ; ordinateur 7,5 ; transitions 7,5) |

La note a baissé à la huitième : les gestes étaient jugés pour la première fois, et de près. Les remarques ont été traitées avant la relecture suivante, sauf celles gardées en section 7.

La onzième n'a trouvé aucun défaut bloquant. Après elle :
- « Cap sur ailleurs » et « À deux pas » partageaient la même pose : la première lit maintenant sa carte.
- Les films 01 et 03 faisaient croire que la photo se déchirait après les textes. Mesuré dans la page : la déchirure part à la même image. Les deux films ont été refaits image par image.
- Relevé en même temps sur l'iPhone : la carte « Ton premier tampon » montrait un cachet rouge avant toute visite, la page est maintenant vierge ; les éclats de la fête ne traversent plus les gants ; le grain bouge dès sa montée dans l'introduction.

**La scène de l'introduction a ensuite été redessinée**, parce que le grain regardait la photo tomber au lieu de la coller. Un nouvel agent l'a notée deux fois, seule, puis un autre l'a notée sans rien savoir des deux premières :

| Relecture de cette scène | Note |
|---|---|
| 12, première version | 6,9 (première ouverture 7,4 ; quotidienne 7,0 ; ordinateur 6,2 ; jeu du personnage 6,3) |
| 13, même agent, après corrections | 7,8 (première ouverture 8,1 ; quotidienne 8,0 ; ordinateur 7,0 ; jeu du personnage 7,7) |
| 14, agent neuf, sur les films de ce dossier | 8,3 (première ouverture 8,4 ; quotidienne 8,1 ; ordinateur 7,8 ; jeu du personnage 8,0 ; identité et fidélité 9,0) |

Après la treizième : les mains se ferment sur le bord avant de s'ouvrir pour lisser, elles ne traînent plus sous la photo, le sac garde le même dessin, le jaune sort avant que la barre n'apparaisse, le petit grain rebondit moins, et sur ordinateur le grain est plus grand d'un sixième, ne mord plus sur le logo, et ses deux bras passent derrière la photo avec le corps.

**Laissé ouvert, relevé par la quatorzième**, du plus gênant au plus léger :
- Le petit grain est découvert par la déchirure plus qu'il ne surgit. Dans « Comme d'hab ? », après une visite et dans une ville nouvelle, il part sous la photo et reparaît au-dessus : rien ne relie les deux.
- Le lissage dure trois images au quotidien : trop court pour bien se lire.
- Le sol descend pendant qu'il plaque la photo.
- Après une visite, le timbre de la ville se déchire sur la fiche, qui est une autre image.
- À la première ouverture, il guette un quart de seconde presque sans bouger.
- Sur ordinateur, il reste un vide à gauche. « À la une » se colle une fois tout arrêté.
- Au ralenti seulement : un léger jour sous la casquette au salut, les poings fermés une image avant le contact, la ligne de sol du petit grain qui apparaît d'un coup.

**iPhone**, par des agents neufs : 7,3, puis 7,6, puis 7,8 avec la nouvelle scène (introduction 7,5 ; gestes 8 ; tampon 8,3 ; passages 8,3 ; petit iPhone 7). Les corrections faites après cette dernière note n'ont pas été renotées : mains détachées des bras, bras qui barrait la casquette, grain qui rétrécissait sur place, saut de côté quand on coupe l'introduction.

**L'objectif de plus de 9 n'est atteint par aucune relecture, ni sur le site, ni sur l'iPhone, pour la version de ce dossier.**

## 7. Choix assumés et limites

- À 320 x 568, les deux autres envies passent sous l'écran : le café, sa raison et son horaire d'abord.
- « Coffee Club » : son point d'intérêt n'est réglé que dans la démonstration, à saisir dans les données à la mise en ligne.
- Sous la une, au téléphone, la place de la barre flottante reste libre.
- Première ouverture : le grain salue, puis colle la une. Deux gestes pour deux secondes, c'est voulu.
- Le cachet reste lisible environ une seconde après la frappe : plus longtemps, il retarderait le ticket et les stickers.
- Ordinateur : l'Accueil suit la même composition que le téléphone, élargie. Une vraie double page serait une étape suivante ; « Un peu différent » et « Surprends-moi » y restent des liens, faute de place pour deux boutons.
- Première visite, au téléphone : la question sur la mesure d'audience arrive après l'introduction et couvre « Voir le café » jusqu'à la réponse. Elle existait avant, elle n'a pas été touchée.
- Pendant le défilement, le grain replié peut passer sur un bouton. À l'arrêt, il s'écarte.
- L'attente est le geste le plus discret : le pied et les paupières vivent, le corps à peine.
- Namur et Maastricht montrent des affiches de démonstration, pas des photos de cafés.
- Les films du site viennent de Chromium. La CI rejoue les parcours dans WebKit, le moteur de Safari.
- Pas vu : un vrai téléphone en main, la vibration, VoiceOver à l'oreille, la fluidité réelle. Le fond de carte ne se charge pas dans l'environnement de développement.

**iPhone**
- Pas vérifié : un vrai toucher pour passer l'introduction (la coupure est jouée par un argument de lancement), VoiceOver, un vrai iPhone (fluidité, vibration), l'ouverture par lien, notification ou raccourci, iOS 16, le paysage, les écrans de 320 et 430 points.
- Images par seconde : le simulateur en enregistre 35 à 75. C'est l'enregistreur qui en saute.
- La fin du saut, la prise et le lissage gagneraient à être plus marqués. L'outil du tampon est rectangulaire, son empreinte est ronde : c'est le dessin d'origine.
- Si le site tarde à la première ouverture, le grain attend en ouvrant et refermant les mains.

## 8. Tests

- Types : 0 erreur. Build de production réussi. 1 263 tests unitaires et de service verts.
- GitHub, sur `d2b8620` (même code que `d97acc2`) : types, build et les trois lots de tests navigateur (Chromium et WebKit) verts, [exécution 52979418153](https://github.com/qservais/wheres/actions/runs/52979418153).
- iPhone, sur `a437a19` : 27 suites Swift sur 27, compilation Xcode réussie, 5 040 places identiques à celles du site. Regardé sur iPhone 17e et iPhone SE, iOS 27.3.
