# Accueil iPhone · quatrième dossier de revue (#219)

Le grain n'est plus une suite d'images découpées : l'app le redessine à chaque image, avec les mêmes onze gestes et la même partition que le site.

- **App** : version 1.0.0, build 1, construite comme pour la diffusion, avec les seuls arguments de démonstration en plus. Le commit exact est dans la demande de fusion. Rien sur TestFlight.
- **Simulateurs** : iPhone de 390 points et iPhone SE (3e génération, 375 points), iOS 27.3. Aucun vrai iPhone.
- **Données** : démonstration, mardi 22/12/2026 à 11 h. Membres, visites, bons et cafés de Namur inventés. Les cafés de Liège sont vrais et ne portent aucune offre inventée.
- Les gestes des films sont joués par des arguments de lancement, pas par un doigt.

## Ce qui a changé

- Onze gestes en vrai dessin : photo, tampon, marche, gorgée, salut, signe, joie, guet, carte, attente, grain du menu.
- Introduction : le grain se tasse, s'étire, passe derrière la photo, puis le petit ressort par le bas. Il garde le même geste du début à la photo. « À la une » se colle en dernier.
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
| `intro-390-*`, `intro-petit-*` | Première ouverture et ouverture quotidienne : à la une, Comme d'hab, nouvelle ville, après une visite. Sur le petit iPhone : après une visite, seulement la première ouverture ; ses premières ouvertures sont sans ralenti |
| `tampon-*` | Visite confirmée, tampon, ticket, sticker |
| `changement-idee-*`, `a-deux-pas-390`, `barre-*` | Les passages de l'Accueil ; `a-deux-pas-390-retour-ralenti` : le retour à la une |
| `gestes-avant-apres` | Neuf gestes, avant à gauche, après à droite, à 144, 96 et 64 points, vitesse réelle puis ralenti. Rendu sur Mac avec le dessin de l'app |
| `gestes-dans-app-390` | Les onze gestes dans l'app |

## Tests

27 suites Swift sur 27, sur le code de ce dossier. Mêmes places que le site pour l'introduction et les gestes : 3 780 comparées, toutes identiques.

## Mesures

Temps de dessin d'une image de 432 × 432 pixels, sur le processeur du Mac, hors de l'app. Il compare les trois solutions entre elles ; ce n'est pas une mesure d'iPhone.

| | Dessin de l'app | Scène Swift du ZIP | Courbes Lottie du ZIP |
|---|---|---|---|
| Photo, médiane / 95e centile | 0,40 / 0,45 ms | 0,67 / 0,73 ms | 0,77 / 0,82 ms |
| Tampon, médiane / 95e centile | 0,39 / 0,45 ms | 0,71 / 0,76 ms | 0,85 / 0,93 ms |
| Lecture | 8 ms, onze gestes | 16 ms, photo seule | 33 ms, photo seule |

- « Courbes Lottie » : lues par un petit lecteur écrit pour l'occasion, pas par la bibliothèque Lottie. Elle n'a pas été essayée : il faudrait la télécharger.
- Les SVG du ZIP n'ont pas de temps de dessin : iOS ne les anime pas sans page web, ce qui est exclu.
- Poids : 1,27 Mo de gestes ajoutés, environ 0,97 Mo d'images retirées.
- Mémoire de l'app sur la galerie des onze gestes, dans le simulateur : 54 à 64 Mo.
- Images par seconde : non mesurées. L'enregistrement du simulateur en saute trop pour donner un chiffre honnête.

**Choix** : le dessin de l'app. Ce sont les originaux de Where's Coffee, il est le plus rapide des trois et n'ajoute aucune bibliothèque.

## Durées

La partition dure 1 s chaque jour et environ 2 s la première fois. Si la page n'est pas prête, le grain attend, 6 s au plus. Après une visite, l'ouverture attend le site 2,5 s, puis montre la une ordinaire. Dans les films, l'attente est allongée par un Mac chargé.

## Relectures

Quatre agents qui n'avaient pas écrit le code : deux sur le code, deux sur les images. **Note artistique : 7,3 puis 7,6 sur 10. Le 9 n'est pas atteint.** La seconde note porte sur les films d'avant les dernières corrections ; ceux de ce dossier n'ont pas été renotés.

| Seconde note | |
|---|---|
| Introduction | 7 |
| Gestes de la mascotte | 8 |
| Tampon | 8 |
| Passages d'une une à l'autre | 8 |
| Petit iPhone | 7 |

**Corrigé après la seconde relecture**
- L'outil et le grain étaient coupés sous l'heure au moment du tampon : ils passent entiers.
- « À la une » attendait la fin du geste du grain : elle se colle dès la photo découverte.
- La déchirure marquait un arrêt sous l'en-tête : elle monte d'un trait.
- Code : le haut de l'écran pouvait changer de couleur sous l'introduction ; quatre points mineurs.

**À trancher, car cela change la scène commune avec le site**
- Le grain regarde tomber la photo, il ne la colle pas de ses mains. C'est la remarque la plus importante : il faut une pose nouvelle, mains sur le bord du papier.
- Quand il passe derrière la photo, le sol descend et il flotte un instant. Dans « Comme d'hab », il part assis avec son tabouret.
- L'outil est rectangulaire, son empreinte est ronde.

**Laissé tel quel**
- Guet : la main devient très fine sur une pose intermédiaire, et le bras part un peu après la déchirure. Gorgée, signe et attente sont discrets à 64 points. Ces dessins sont communs avec le site.
- Le logo paraît pâle sur les toutes premières images : c'est le fondu qu'iOS fait lui-même depuis l'écran de lancement.
- Le grain commence par le geste de la dernière ouverture, le temps de connaître la page : il peut photographier avant « Comme d'hab ».
- « Tamponné ! » se lit deux fois, sur le bandeau puis sur le ticket.
- L'heure reste foncée quelques images sur le Cobalt, juste avant l'arrivée du sticker.
- Vers « À deux pas », quand l'enregistrement saute des images, l'heure peut blanchir jusqu'à 0,2 s avant le passage du bord (planche 04). Sur un film plus fluide, elle change au bon moment.

## Pas vérifié

- Passer l'introduction d'un vrai toucher ; VoiceOver ; lien direct ouvert par iOS, notification, raccourci.
- Vrai iPhone, iOS 16, paysage, largeurs de 320 et 430 points avec cette version.
- « Réduire les animations » n'a pas été refilmé avec cette version.
- Ouverture quotidienne après une visite sur le petit iPhone, avec cette version : le site de démonstration a répondu après 2,5 s, la une ordinaire s'est affichée. Vue sur 390 points.

Retour arrière : cette branche n'est pas fusionnée ; `main` et l'app en ligne n'ont pas changé.
