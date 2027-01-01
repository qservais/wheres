# Accueil iPhone, tour 4 de la scène commune : la prise, le saut et la visite (issue 219)

Demande de Quentin du 01/01/2027, après la revue à 8,5/10. Même scène que le site, dessinée par l'app. Ni refonte, ni mascotte redessinée. Rien n'est fusionné, en ligne ou sur TestFlight.

| | |
|---|---|
| Branche et PR | `claude/accueil-iphone-219`, PR 261 (brouillon) |
| Code filmé | `541dff70`, app 1.0.0 (build 1), scène commune `695b9cc9` : les 20 films d'introduction et les planches 01 à 05. `tampon-390` et planche 06 : `1e889ed0`. Planche 07 et `tampon-petit` : `16322465` |
| Avant | `63ea5193`, dossier [`../tour-4/`](../tour-4/), laissé tel quel : c'est pourquoi celui-ci s'appelle `tour-5` |
| Simulateurs | iPhone 17e (390 points) et iPhone SE (375 points) |

**Données de démonstration** : mardi 22/12/2026 à 11 h, membres et visites fictifs, cafés de Namur inventés. « Ton café du mardi », l'absence de photo au Péristyle et la visite chez Grain sont aussi de la démonstration. Les gestes sont joués par des arguments de lancement, pas par un doigt.

## 1. Ce qui a changé

| | Remarque | Maintenant | Voir |
|---|---|---|---|
| P1 | Il rattrape puis soulève la photo | Il guette, reçoit, ploie, presse, lisse des deux mains, plaque le coin et lâche. La feuille descend à sa place et ne remonte pas. Au contact il reste au plus bas et pèse dessus | 01, 03 |
| P1 | Corps derrière, mains devant, taille qui change | Un seul calque, une seule taille. Il passe entier derrière la feuille ; le petit grain ne sort qu'une fois le grand caché, et posé sur la photo il ne se voit que sous la déchirure | 01, 03 |
| P1 | La carte de Liège devient un ticket | La feuille est le ticket de la page, rendu par la même vue en deux encres, puis découvert en couleurs. Aucune ville dans le code : vu à Liège et à Namur | 04 |
| P1 | Attente | Les attentes de 2,5 s et de 6 s sont supprimées. La feuille a 0,35 s au plus pour être prête ; sinon l'Accueil paraît tout de suite. Avec un serveur muet, l'introduction part aussi tôt | |
| P1 | « Tamponner » revient après un tampon | **Vrai défaut de l'app**, pas de la démonstration. Voir la partie 2 | 06, 07 |
| P2 | Rythme | 2 s la première fois, 1 s ensuite, lues dans la partition du site | 01, 02 |
| Relecture | La bande jaune s'arrêtait avant le bas de l'écran sur « Comme d'hab ? » | Elle va jusqu'en bas, quelle que soit la photo | 03, 05 |
| Relecture | Le grain changeait de taille et le sol remontait en plein geste | La scène se mesurait sur une place supposée, puis sur la vraie. Elle se mesure une seule fois, avant que le grain n'entre. Page inconnue à temps, ou qui bouge : l'Accueil paraît tout de suite | 01, 02, 05 |
| Relecture | Le petit grain sortait devant « COFFEE? » | À côté de la photo, il reste sous le papier et le logo, qui le découvrent en partant | 02, 04 |
| Relecture | Le trait rouge du titre arrivait 1,5 à 2 s trop tard | Il part dès que la page est découverte | films |
| Relecture | « Revoir ma visite » absent à Namur sur iPhone SE | Un nom de café sur deux lignes le poussait sous la barre. Le ticket se resserre, il se voit dès l'arrivée | 05, films |
| P2 | Vide après le logo | Les bandes restent jusqu'à ce que le bord de la page les emporte | 01, 02 |

### Le film « après une visite » du dossier précédent

Il montrait la une au lieu du ticket de chez Grain. **C'était la prise, pas l'app** : sur ce Mac, le site de démonstration met 5 à 43 s à répondre au nom du membre, et l'app était coupée avant. Rien n'était donc gardé sur le téléphone.

- Lancements à froid avant la réponse : 0 ticket sur 7.
- Une fois la réponse reçue : 6 lancements, 5 prises lisibles, 5 tickets. La sixième prise est trop courte pour juger.
- Si la réponse n'est jamais arrivée, l'Accueil montre la une, puis passe à « Dans ton carnet » quand elle arrive.

Ces essais ont révélé un autre défaut, corrigé : une fois sur huit, la page était lue avant d'être à sa place, et la scène finissait à côté. Depuis, 18 lancements suivis (12 premières ouvertures, 6 quotidiennes) : la feuille finit à chaque fois là où elle a été mesurée. Un passage en ligne ou hors ligne ne déplace plus la page sous elle.

## 2. Après un tampon

La fiche affichait toujours « Tamponner », sans regarder la visite du jour, alors que le serveur n'accepte qu'un passage par café et par jour, plus un « Rebonjour » après deux heures.

| Situation | Bouton |
|---|---|
| Visite confirmée aujourd'hui | « Voir ma visite » |
| Rebonjour possible : deux heures passées, pas encore obtenu | « Tamponner à nouveau » |
| Visite seulement notée, ou le lendemain dans la ville du café | « Tamponner » |

La visite du jour est gardée sur l'iPhone jusqu'au soir, pour ce compte seulement : l'état tient sans réseau et après une relance. Une visite tamponnée ailleurs est reconnue quand la fiche se lit en ligne.

**À savoir** : le ticket « Dans ton carnet » est aussi gardé deux heures sur l'iPhone, pour s'afficher sans attendre. Il ne contient ni prénom, ni boisson, ni bon. Avant ce tour, aucune visite n'était écrite.

## 3. Les deux états à confirmer

- **Très grand texte hors ligne** : plus grande taille d'accessibilité, page non défilée. Le nom du café et « Voir le café » sont entiers dès l'ouverture, sur 17e et SE, sur la une et « Comme d'hab ? » (planche 07).
- **Café sans photo** : affiche à la tasse couronnée sur la une, « Comme d'hab ? » et « À deux pas », grain attablé sur la fiche. Rien de vide, une seule mascotte par écran (planche 07).

## 4. Contrôles

- 27 suites Swift sur 27. Le test de la mesure unique échoue si l'on remet l'ancienne règle.
- Chaque film d'introduction regardé image par image, toutes les 120 ms : contenu conforme au nom, taille du corps et hauteur du sol constantes, aucun petit grain devant « COFFEE? ».
- App et site comparés : 11 144 places, 15 gestes, aucune différence.
- Relecture du code par un agent neuf : aucun point bloquant, sept remarques corrigées sur huit. La huitième : l'enchaînement de l'introduction (toucher, arrière-plan, VoiceOver) n'a pas de test unitaire ; le délai en a un depuis.
- Relecture des images par un agent neuf, sur la version précédente (`16322465`) : aucun point bloquant, 7,5/10 pour la première ouverture, 7/10 pour la quotidienne. Corrigés depuis : la bande jaune, le sac du petit grain qui dépassait de la photo, l'appui relâché trop tôt, la main gauche qui quittait la feuille. Restent les passages en une seule image (poings puis paumes, accroupi puis étiré) : ils demandent de nouveaux dessins. Ces images-ci n'ont pas encore été relues par un œil neuf.
- Relecture du code de la mesure unique par un agent neuf (`541dff70`) : aucun point bloquant. Trois remarques corrigées après les films : feuille à pois imprimée trop tôt, grain qui pouvait entrer sans ticket prêt, 0,8 s d'attente de trop pour un membre sans copie du jour. Aucune ne change les images filmées. Rejoué ensuite : ticket sur 17e, et « À la une » sur iPhone 18 Pro (Dynamic Island), deux ouvertures chacun.

## 5. Illustrations à demander à ChatGPT

La même liste que pour le site : huit poses, [partie 5 du dossier du site](https://github.com/qservais/wheres/blob/qs/project-thread-rbpebg/docs/audit/accueil/tour-4/README.md). Rien de plus pour l'iPhone.

## 6. Pas vérifié

- **Trait rouge** : absent sur une prise, jusqu'à la fin du film, juste après un redémarrage du simulateur sur un Mac très chargé. Cause non trouvée. Pas revu depuis : 18 lancements suivis, dont 5 avec le Mac saturé, et 3 films. À surveiller sur un vrai iPhone.
- Un vrai iPhone : fluidité, vibration, durée du lancement. Dans le simulateur, l'écran crème de lancement dure plusieurs secondes sur ce Mac chargé.
- Passer l'introduction d'un vrai doigt, VoiceOver, lien direct, notification, raccourci.
- 320 et 430 points, paysage, iOS 16.
- Sur iPhone SE, une fiche au texte long laisse « Voir ma visite » en partie sous la barre, à l'arrivée. C'était déjà le cas de « Tamponner ».

## 7. Fichiers

| Planche | |
|---|---|
| [01](01-poses-cles-premiere.jpg) | Poses clés de la première ouverture |
| [02](02-quotidienne.jpg) | Tous les jours : À la une, Comme d'hab ?, nouvelle ville, après une visite |
| [03](03-prise-et-saut-avant-apres.jpg) | La prise et le saut, avant et après |
| [04](04-apres-une-visite.jpg) | Après une visite, avant et après, puis à Namur |
| [05](05-petit-iphone.jpg) | iPhone SE |
| [06](06-tampon-avant-apres.jpg) | Le retour sur la fiche, avant et après |
| [07](07-etats.jpg) | Très grand texte hors ligne, sans photo, visite faite ailleurs |

Films dans [`films/`](films/) : `390` pour le 17e, `petit` pour le SE. `-ralenti` : quatre fois plus lent. Les films d'avant sont dans [`../tour-4/films/`](../tour-4/films/).
