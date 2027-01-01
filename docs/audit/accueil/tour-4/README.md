# Accueil dynamique, tour 4 : la prise de la photo, le saut et la visite (issue 219)

Demande de Quentin du 01/01/2027, 8 h 54, après la revue à 8,5/10. L'Accueil et la piste C ne changent pas de direction. La mascotte n'est pas redessinée : tout ce qui suit est du mouvement et de l'intégration. Rien n'est fusionné, en ligne ou sur TestFlight.

| | |
|---|---|
| Branche et PR | `qs/project-thread-rbpebg`, PR 257 (brouillon) |
| Commit du site | `695b9cc` |
| iPhone | `541dff7`, version 1.0.0 (build 1), même scène, `claude/accueil-iphone-219`, PR 261 (brouillon) |
| Avant | site `efd3618`, iPhone `63ea519` (dossier du tour 3), archivés avant d'y toucher |

**Mêmes données partout** : serveur local, mardi 22/12/2026 à 11 h (`scripts/demo-accueil.ts`). Membres et visites fictifs, cafés inventés hors de Liège. Chaque film passe à la vitesse réelle, puis quatre fois plus lentement ; les planches viennent de ces films, à 60 images par seconde.

## 1. Ce qui a changé

| | Remarque | Maintenant | Voir |
|---|---|---|---|
| P1 | Il rattrape puis soulève la photo | Il guette, tend les mains, reçoit, ploie jambes et corps, et la feuille **descend à sa place sans jamais remonter**. Contact à 760 ms : ombre refermée d'un coup, feuille immobile, paumes à plat. Il reste au plus bas et pèse dessus 100 ms, sans se relever. Les deux mains s'écartent, le regard va vers le coin, la main le plaque, il lâche | 01, 02 |
| P1 | Corps derrière, mains devant, taille qui change | Un seul personnage, d'un bloc, toujours à la même taille. Il passe derrière la photo accroupi, à un instant où rien de lui ne la touche, puis saute entier. Le petit grain de la page n'apparaît qu'une fois le grand entièrement caché | 03 |
| P1 | La main qui se détache pendant le guet | Mains attachées à toutes les images. Un outil compte les morceaux détachés, image par image : zéro sur les cinq gestes (`outils/un-seul-morceau.mjs`) | 01 |
| P1 | La carte de Liège devient un ticket | La feuille est le vrai ticket, lu dans la page (textes, cadre, timbre) et imprimé en deux encres, puis découvert en couleurs. Aucune ville n'est écrite dans le code | 05, 08 |
| P1 | Données absentes, attente | Plus aucune attente. Feuille pas prête à l'instant d'entrer : la page paraît tout de suite. L'introduction ne se joue pas non plus si le grain n'a pas la place (très grand texte sur petit écran) | `intro.spec.ts` |
| P1 | « Tamponner » revient après un tampon | Site : déjà juste, la fiche affiche « Tamponné » et rouvre la visite ; un nouveau tampon revient après deux heures. iPhone : **vrai défaut de l'app**, pas de la démonstration ; la fiche affiche « Voir ma visite » | `rebonjour.spec.ts` |
| P2 | Vide après le départ du logo | Le logo part avec le papier, d'un bloc, pendant que la page se découvre dessous. La déchirure de la photo ne devance jamais la page. Il reste environ 50 ms calmes juste après le saut | 01, 07 |
| P2 | Ordinateur : révéler la gauche | Les titres se découvrent de gauche à droite dès la fin du saut | 07 |
| P2 | Le grain change de place d'un coup | Il ressort de derrière la photo et se pose à sa place exacte dans la page. À côté de la photo, il est sous le papier et le logo : il ne passe jamais devant eux | 04, 07 |

**Rythme, première ouverture (2 s)**

| Demandé | Obtenu |
|---|---|
| 0 à 450 ms, intention et regard | 0 à 430 |
| 450 à 820, réception | 430 à 760 (contact) |
| 820 à 1120, pression et lissage | 760 à 1055 |
| 1120 à 1460, relâchement et saut | 1055 à 1385 |
| 1460 à 2000, la vraie une | 1390 à 1840, puis la page immobile |

Une soixantaine de millisecondes d'avance à chaque temps : le contact plus tôt laisse vivre le maintien et réduit le vide après le saut. **Tous les jours (1 s)** : le lissage et le guet disparaissent ; il reçoit, presse, lâche et saute, à la même vitesse de geste.

## 2. Contrôles image par image

| Contrôle | Résultat |
|---|---|
| Mains et bras | Aucun morceau détaché, 60 images par seconde, de face et de côté, première fois et quotidien |
| Contacts | La photo ne remonte à aucune image entre la réception et le contact (`intro.test.ts`) |
| Passage derrière | À cet instant, aucun point du personnage ne touche la photo, de 320 à 1440 px (`intro.test.ts`) |
| Échelle | Une seule taille tant qu'il est visible ; la feuille le cache entièrement avant le changement (`intro.test.ts`) |
| Bord de l'écran | Aucun membre coupé à 320 et 390 px, hors entrée par le bas |
| Réduire les animations | Pas d'introduction, la page directement |
| Passer | Un toucher, une touche ou un défilement : la page en 150 ms, sans rien ouvrir |

## 3. Les deux états à confirmer (site)

- **Très grand texte hors ligne** (planche 08) : à 390 px, le nom et « Voir le café » sont à l'écran dès l'ouverture, sans défiler. À 320 px avec le texte à 200 %, il faut défiler : la place n'existe pas.
- **Vrai état sans photographie** (planche 08) : une ville dont aucun café n'a de photo, avec l'affiche à la place, introduction comprise.

## 4. iPhone

[Dossier complet](https://github.com/qservais/wheres/blob/a1fc816af635adf678da2cdf16e24b363c37293a/docs/audit/accueil/iphone/tour-5/README.md) : 7 planches, 34 films, iPhone 17e et iPhone SE. Il s'appelle `tour-5` parce que `tour-4` garde les images d'avant.

- Même scène que le site, dessinée par l'app : 11 144 places comparées, aucune différence. 27 suites de tests sur 27.
- La scène se mesure une seule fois, avant que le grain n'entre : sa taille et le sol ne bougent plus.
- Le ticket de la visite reste deux heures sur l'iPhone, sans prénom, boisson ni bon, et la visite du jour jusqu'au soir.

## 5. Illustrations à demander à ChatGPT

Le mouvement est au bout de ce que les dessins actuels permettent. Chaque pose se dessine dans le carré de 256 sur 256 des gestes, semelles sur la même ligne que `17-lookout`, mêmes épaisseurs de trait, sac compris, mains et bras en tracés séparés.

| Priorité | Pose | Instant | Aujourd'hui |
|---|---|---|---|
| 1 | **Main à plat, vue de dos** : paume écrasée sur le papier, doigts ouverts. De face et de côté | 760 à 1055 | la main du salut, tournée : elle se lit comme un « bonjour » |
| 1 | **Main qui tient un bord** : pouce devant, quatre doigts derrière la feuille. De face et de côté | 560 à 735 | le poing de la joie, posé sur l'image |
| 1 | **Poussée** : corps penché vers le mur, deux paumes à plat, jambe arrière tendue, visière relevée | 760 à 860 | le corps du guet, écrasé puis redressé |
| 2 | **Lissage vers le coin** : épaule engagée, regard sur le coin, bras qui passe devant le sac | 935 à 1055 | bras qui s'ouvrent |
| 2 | **Main mi-fermée** : entre la main ouverte et le poing | 560, 1150 et au quotidien | changement en une image |
| 2 | **Du salut aux mains levées** : une pose intermédiaire, de face et de trois quarts | 367 à 383 | changement en une image |
| 3 | **Élan et saut de profil** : bras en arrière, jambes tendues puis repliées, vraies chaussures | 1150 à 1385, ordinateur | jambes reconstruites à partir du dessin 22 |
| 3 | **Petit grain qui sort de derrière une feuille** : une main sur le bord, tête penchée | 1450 à 1690 | le photographe monte d'un bloc |

## 6. Relectures indépendantes

Trois relecteurs neufs, l'un après l'autre, sans connaître les notes précédentes : **7, puis 7,5, puis 8/10** (première ouverture 8, quotidienne 8, ordinateur 7). Après la troisième : toujours deux bras visibles sur ordinateur, poings dégagés à l'élan, coin calé sous la main, marge à droite, sol présent dès la première image, corps qui pèse sur la feuille au contact sans se relever, petit grain découpé par la déchirure. Un quatrième relecteur neuf, sur le site et l'iPhone ensemble : site **8** (première) et **7** (quotidienne), iPhone **7,5** et **7**, ordinateur **6,5**. Il lit bien un collage à la première ouverture ; au quotidien, sans lissage, le geste se lit plutôt « il rattrape et cale ».

| Sa remarque | Suite |
|---|---|
| Le petit grain sort devant « COFFEE? » (nouvelle ville, après une visite) | corrigé, `695b9cc` |
| Poings puis mains ouvertes en une image ; prise de côté peu crédible sur ordinateur | demande des dessins, tableau ci-dessus |
| iPhone SE : le personnage changeait de taille en plein geste | corrigé, `541dff7`, avec un test |
| Lissage timide | les deux mains restent sur la feuille ; une main à plat, de dos, le rendrait lisible |

Un cinquième relecteur neuf, sur les derniers films de l'iPhone : **8** (première) et **7** (quotidienne). Taille du personnage et sol mesurés constants, aucun membre détaché, raccord exact sur les tickets. Ce qu'il reproche encore :

- **Au quotidien, ni lissage ni logo posé longtemps** : c'est le choix de simplifier plutôt que de compresser tous les gestes dans une seconde.
- **Élan bref et bras qui redescendent en une image au relâcher** : léger à vitesse réelle, il manque les poses intermédiaires du tableau ci-dessus.

## 7. Pas vérifié

- Un vrai iPhone, VoiceOver à l'usage, le ressenti du doigt.
- La fluidité sur un téléphone ancien : les films sont calculés image par image.
- Safari à la main : WebKit est vu par la CI seulement.

## 8. Fichiers

| Planche | |
|---|---|
| [01](01-poses-cles.jpg) | Poses clés de la première ouverture |
| [02](02-avant-apres-la-prise.jpg) | La prise, avant et après |
| [03](03-fin-du-saut.jpg) | La fin du saut, avant et après, image par image |
| [04](04-quotidienne.jpg) | Tous les jours : À la une, Comme d'hab ?, nouvelle ville, après une visite |
| [05](05-apres-une-visite.jpg) | Après une visite, avant et après |
| [06](06-petit-iphone.jpg) | Petit iPhone, 320 px |
| [07](07-ordinateur.jpg) | Ordinateur, avant et après |
| [08](08-etats.jpg) | Très grand texte hors ligne, sans photo, ticket d'une autre ville |

Films dans [`films/`](films/) : `avant-apres-*` côte à côte, les autres seuls.
