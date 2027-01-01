# Accueil iPhone · quatrième dossier de revue (#219)

Le grain n'est plus une suite d'images découpées : l'app le redessine à chaque image, avec les mêmes gestes et la même partition que le site. Dans l'introduction, il attrape maintenant la photo et la colle de ses mains.

- **App** : version 1.0.0, build 1, construite comme pour la diffusion, avec les seuls arguments de démonstration en plus. Le commit exact est dans la demande de fusion. Rien sur TestFlight.
- **Simulateurs** : iPhone de 390 points et iPhone SE (3e génération, 375 points), iOS 27.3. Aucun vrai iPhone.
- **Données** : démonstration, mardi 22/12/2026 à 11 h. Membres, visites, bons et cafés de Namur inventés. Les cafés de Liège sont vrais et ne portent aucune offre inventée.
- Les gestes des films sont joués par des arguments de lancement, pas par un doigt.

## Ce qui a changé

- Onze gestes en vrai dessin : photo, tampon, marche, gorgée, salut, signe, joie, guet, carte, attente, grain du menu.
- Introduction : le grain lève les bras, attrape la photo au vol (433 ms), la plaque (500 ms, vibration légère), la lisse, puis saute derrière elle. Le petit grain de la page prend la suite. « À la une » se colle en dernier.
- Ses mains restent au bout de ses bras quand il ferme les poings, et il prend sa taille dès l'entrée, au lieu de rétrécir devant la photo.
- L'heure change de couleur quand le bord ou l'aplat la croise.
- Changement d'idée : la photo se déchire vers le haut et le nouveau grain joue tout de suite son geste. « Cap sur ailleurs » lit sa carte.
- « À deux pas » : toute la page se déchire d'un seul bord, du bas jusqu'à l'heure, qui change de couleur quand il la croise.
- La une affichée ne change plus pendant que l'introduction la découvre.
- Tampon : la gomme s'écrase davantage au contact. L'encre n'apparaît qu'au coup, une fois la visite confirmée. L'outil sort entier de l'écran, l'empreinte est un peu plus petite, le ticket ne croise plus ses textes, les woffees se comptent avant l'arrivée du sticker.
- « Ton premier tampon » : aucune encre avant une première visite.
- Hors ligne : « Hors ligne : page gardée. », sur une ligne.
- La barre se refermait déjà d'un seul tenant, sans fondu : rien n'a changé.

## Planches

| Planche | Contenu |
|---|---|
| `01-intro-quotidienne` | À la une, Comme d'hab, nouvelle ville |
| `02-intro-premiere-et-apres-visite` | Première ouverture, puis après une visite |
| `03-tampon-390` | Le tampon, pose par pose |
| `04-idees-deux-pas-barre` | Changement d'idée, « À deux pas », barre |
| `05-intro-petit-iphone` | Trois ouvertures quotidiennes et une première ouverture après une visite, sur iPhone SE |
| `06-svg-lottie-natif` | Photo puis tampon. De haut en bas pour chacun : scène Swift du ZIP, courbes Lottie du ZIP, dessin de l'app |

## Films

Un film `-ralenti` est le même, quatre fois plus lent.

| Film | Contenu |
|---|---|
| `intro-390-*`, `intro-petit-*` | Première ouverture et ouverture quotidienne : à la une, Comme d'hab, nouvelle ville, après une visite. Sur le petit iPhone, les premières ouvertures sont sans ralenti |
| `intro-390-animations-reduites` | Ouverture avec « Réduire les animations » : pas de personnage, un simple fondu |
| `tampon-*` | Visite confirmée, tampon, ticket, sticker |
| `changement-idee-*`, `a-deux-pas-390`, `barre-*` | Les passages de l'Accueil ; `a-deux-pas-390-retour-ralenti` : le retour à la une |
| `gestes-avant-apres` | Neuf gestes, avant à gauche, après à droite, à 144, 96 et 64 points, vitesse réelle puis ralenti. Rendu sur Mac avec le dessin de l'app |
| `gestes-dans-app-390` | Les onze gestes dans l'app |

## Tests

27 suites Swift sur 27, sur le code de ce dossier. Mêmes places que le site pour l'introduction et les gestes : 5 040 comparées, toutes identiques. Deux contrôles de plus : bras et gants changent ensemble, une coupure part de là où est le grain.

## Mesures

Temps de dessin d'une image de 432 × 432 pixels, sur le processeur du Mac, hors de l'app. Il compare les trois solutions entre elles ; ce n'est pas une mesure d'iPhone.

| | Dessin de l'app | Scène Swift du ZIP | Courbes Lottie du ZIP |
|---|---|---|---|
| Photo, médiane / 95e centile | 0,40 / 0,45 ms | 0,67 / 0,73 ms | 0,77 / 0,82 ms |
| Tampon, médiane / 95e centile | 0,39 / 0,45 ms | 0,71 / 0,76 ms | 0,85 / 0,93 ms |
| Lecture | 8 ms, onze gestes (mesuré avant les quatre dessins de la nouvelle scène) | 16 ms, photo seule | 33 ms, photo seule |

- « Courbes Lottie » : lues par un petit lecteur écrit pour l'occasion, pas par la bibliothèque Lottie. Elle n'a pas été essayée : il faudrait la télécharger.
- Les SVG du ZIP n'ont pas de temps de dessin : iOS ne les anime pas sans page web, ce qui est exclu.
- Poids : 1,23 Mo de gestes ajoutés, environ 0,97 Mo d'images retirées.
- Mémoire de l'app sur la galerie des onze gestes, dans le simulateur : 54 à 64 Mo.
- Images par seconde : l'enregistrement du simulateur en garde 35 à 75 selon les prises. C'est l'enregistreur qui en saute ; ce n'est pas la fluidité d'un iPhone.

**Choix** : le dessin de l'app. Ce sont les originaux de Where's Coffee, il est le plus rapide des trois et n'ajoute aucune bibliothèque.

## Durées

La partition dure 1 s chaque jour et environ 2 s la première fois. Si la page n'est pas prête, le grain attend, 6 s au plus. Après une visite, l'ouverture attend le site 2,5 s, puis montre la une ordinaire. Dans les films, l'attente est allongée par un Mac chargé.

## Relectures

Six agents qui n'avaient pas écrit le code : trois sur le code, trois sur les images. **Note artistique : 7,3, puis 7,6, puis 7,8 sur 10 avec la nouvelle scène. Le 9 n'est pas atteint.** La dernière note porte sur les films d'avant les corrections ci-dessous ; ceux de ce dossier n'ont pas été renotés.

| Dernière note | |
|---|---|
| Introduction | 7,5 |
| Gestes de la mascotte | 8 |
| Tampon | 8,3 |
| Passages d'une une à l'autre | 8,3 |
| Petit iPhone | 7 |

**Corrigé après cette relecture**
- Les mains se détachaient des bras juste avant la prise. Même cause pour le bras droit qui barrait la casquette pendant l'appel du saut.
- Nouvelle ville sur le petit iPhone : le grain rétrécissait sur place. Il entre déjà à sa taille.
- Couper l'introduction pendant qu'il se plaçait le faisait sauter de côté.
- Une introduction coupée pendant l'ouverture de l'app pouvait revenir un court instant (vu dans le code, jamais filmé).
- Film « À deux pas » refait : l'heure change quand le bord la croise.

**À trancher, car cela change la scène ou les dessins communs avec le site**
- Fin du saut : les mains restent devant la photo pendant que le corps passe derrière et rétrécit en glissant à droite.
- La prise manque de choc, le lissage se voit à peine.
- Le haut de l'écran reste vide environ 0,2 s après le départ du logo.
- Après une visite, la carte « Liège » qui tombe n'est pas le ticket découvert dessous.
- L'outil est rectangulaire, son empreinte est ronde. Guet : la main se détache du bras.

**Laissé tel quel**
- À la une : le petit grain est découvert par la déchirure, il ne surgit pas de derrière. Même scène que le site.
- Changement d'idée : les textes changent d'un coup, au départ de la déchirure. La découpe est réservée à la photo, comme demandé.
- Tampon : « Tamponné ! », l'aplat rose et les textes arrivent par un bord droit, le langage de l'app.
- Barre repliée : elle passe devant le grain de « Une part de tarte » pendant le défilement. Il suffit de défiler pour le dégager.
- Première ouverture après une visite : si le site tarde, il referme et rouvre les mains en attendant.
- Le logo paraît pâle sur les toutes premières images : c'est le fondu qu'iOS fait lui-même depuis l'écran de lancement.

## Pas vérifié

- Passer l'introduction d'un vrai toucher (la coupure est jouée par un argument de lancement) ; VoiceOver ; lien direct ouvert par iOS, notification, raccourci.
- Vrai iPhone : fluidité et vibration. iOS 16, paysage, largeurs de 320 et 430 points avec cette version.
- Les films du tampon et de la barre datent du passage précédent ; leur code n'a pas changé depuis.

Retour arrière : cette branche n'est pas fusionnée ; `main` et l'app en ligne n'ont pas changé.
