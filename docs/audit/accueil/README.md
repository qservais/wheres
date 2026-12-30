# Dossier de revue : Accueil dynamique, plusieurs villes, sélections (issue 219)

Demande de Quentin du 30/12/2026. Rien n'est en ligne, rien n'est parti sur TestFlight, rien n'est dans `main`.

| | |
|---|---|
| Branche et PR | `qs/project-thread-rbpebg`, PR 257 (brouillon) |
| Commit du site et du code réuni | `a7e94635dbd61efa6fb0ccae7e989e60880da1b6` |
| Commit compilé pour les captures iPhone | `5b720999d01afcf4f220433d9c181fc74bd96f42` |
| Version et build iPhone | 1.0.0, build 1 : les numéros du projet Xcode, compilés sur le Mac pour le simulateur. Aucun numéro TestFlight, puisque aucun build n'a été envoyé |
| Avant | `bfd8b47` |

Ce dossier sert à la revue : il sera retiré de la branche avant toute fusion, ses images restent lisibles par les liens au commit.

Les membres, les visites et les bons sont fictifs. Namur et Maastricht portent des cafés inventés, dans une base de test seulement. La base de test n'a que quelques vraies photos : ailleurs, un dessin de la marque sur fond de couleur tient la place de la photo. Ce n'est pas un choix de design, en vrai c'est la photo du café.

## Planches du site

| Planche | À regarder |
|---|---|
| `01-avant-apres-telephone.jpg` | l'Accueil entier, avant et après, invité puis membre |
| `02-avant-apres-bureau.jpg` | la même chose à 1280 px |
| `03-unes-telephone.jpg` | les six unes : magazine, Comme d'hab ?, Un peu différent, Surprends-moi, Dans ton carnet, Escale |
| `04-unes-bureau.jpg` | trois d'entre elles à 1280 px |
| `05-villes.jpg` | Liège, le choix de la ville, Namur, Maastricht, Explorer à Namur |
| `06-longues-telephone.jpg` | visite du jour, bon qui finit, sélection mise en avant, membre sans habitude |
| `07-largeurs.jpg` | 320 et 768 px |
| `08-explorer-passeport.jpg` | Explorer et Passeport, avant et après |
| `09-gestion-telephone.jpg`, `10-gestion-bureau.jpg` | les sélections dans la Gestion : automatique, programmée, aperçu |

Films (`films/`) : changement d'idée au téléphone, au bureau et avec les animations réduites, changement de ville, défilement, aller vers Explorer et retour.

## Planches de l'iPhone

Dix planches, trois films et leur LISEZ-MOI, sur la branche `claude/accueil-iphone-219` (commit `21903711`) : https://github.com/qservais/wheres/tree/claude/accueil-iphone-219/docs/audit/accueil/iphone Rendus du simulateur, application compilée avec Xcode. Une photo d'un vrai café placée sous un nom inventé et une offre inventée chez un vrai café ont été écartées du dossier.

## Sélections : comment ça marche

1. Sans rien faire, l'Accueil choisit un thème par semaine pour chaque ville, avec les cafés qui le portent.
2. Dans la Gestion, réservée aux administrateurs, on prépare une sélection : thème, titre, introduction, deux adresses épinglées au plus, adresses écartées.
3. On la publie ou on la programme, à l'heure de la ville. À la fin, l'automatique reprend.
4. L'aperçu montre l'Accueil avant, pendant et après.
5. « Mettre en avant » la fait passer devant l'objectif du passeport, jamais devant un bon qui va expirer.

## Écarts avec les maquettes

| Écart | Raison |
|---|---|
| « carnet » reste dans quatre phrases de l'Accueil seulement | les maquettes validées le disent, la règle du projet dit « passeport » |
| « Pas encore dans ton passeport, dans ton quartier habituel. » au lieu de « Un café en dehors de tes habitudes. » | une raison que le membre peut vérifier |
| Solde de woffees et « Autour de moi » gardés au bureau | fonctions existantes, demandées préservées |
| « Masquer pour aujourd'hui » ajouté sous « Comme d'hab ? » | réglage existant |
| Bloc « Selon l'envie » et phrase « Aucun établissement ne paie… » ajoutés | liens utiles au référencement et promesse d'indépendance |
| La barre du bas du site ne change pas | grain et transformation non négociables ; l'Accueil s'ouvre par le logo |
| Bloc « Comme d'hab ? » gardé aussi dans Explorer | rien n'est retiré |
| Sur le ticket du carnet, timbre de la ville quand aucun sticker n'est gagné | ne pas montrer un sticker non acquis |
| Les sélections ne se modifient pas depuis l'app | elles se gèrent dans la Gestion du site |
| L'aperçu de la Gestion montre la vue d'un invité | c'est la seule commune à tout le monde |

## À juger en particulier

- Cobalt sur rose : contraste de 4,2 pour 1, comme sur les maquettes, sous le seuil de 4,5 pour le petit texte.
- Le cadrage des photos dépend du point d'intérêt de chaque fiche, absent de la base de test.
- Une adresse sans photo ne fait jamais la une.
- Une ville sans plan dessiné montre son timbre.
- iPhone : la barre du bas repliée couvre un bout du contenu pendant le défilement.
- iPhone : le bandeau « Ton premier tampon » parle du tampon alors que la barre repliée le cache.
- Petit iPhone : la ligne « Autour de moi | Explorer » peut passer sous la barre.
- iPhone : les stickers gardent le contour blanc et l'ombre du kit validé.

## Essais

- Site : types et build sans erreur, 619 tests unitaires et de service verts en local sur la branche. CI entièrement verte au commit du site (`a7e9463`) : types, build, tests, Chromium et WebKit.
- iPhone : 26 suites de tests Swift vertes sur le Mac. Contrôle Android vert.
- Relectures indépendantes du code et du rendu, site et iPhone : remarques corrigées.

## Pas vérifié

Vrai téléphone, VoiceOver à l'oreille, mode avion sur iPhone, Safari à la main. Le fond de carte ne se charge pas dans l'environnement de développement : pas de capture de la Carte du site ici.
