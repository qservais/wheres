# Décisions de Quentin

Les plus récentes d'abord. Une ligne par décision importante. Une décision remplacée reste, avec le renvoi. En cas de conflit, la plus récente l'emporte.

| Date | Décision | Pourquoi | Portée |
|---|---|---|---|
| 30/12/2026 | **Un vrai Accueil, sur l'iPhone et sur le site** : sa une change avec le membre et le moment (escale, « Dans ton carnet », « Comme d'hab ? », magazine). Direction artistique et principes du dossier préparé avec ChatGPT validés ; les maquettes font foi, mots compris : leurs phrases avec « carnet » s'écrivent à l'Accueil, et nulle part ailleurs. L'app retrouve « Comme d'hab ? », « À deux pas », les tris et le café au hasard. Conception : `docs/superpowers/specs/2026-12-30-accueil-dynamique-design.md` | une raison d'ouvrir l'app chaque jour, la même logique partout | Accueil, site et app, issue 219 |
| 30/12/2026 | **Plusieurs villes, plusieurs pays** : la ville se choisit une fois et vaut pour l'Accueil, Explorer, la Carte et le Passeport. Sans ville connue, on propose le choix, on ne retombe jamais sur Liège. Aucune nouvelle ville n'est ouverte par ce chantier | préparer Namur, Maastricht et la suite sans tout refaire | site et app, issue 219 |
| 30/12/2026 | **Sélections de l'Accueil, option C** : automatiques par défaut, et la rédaction peut en modifier une, la programmer ou la mettre en avant depuis la Gestion | un Accueil qui vit seul et qu'on peut quand même diriger | Gestion, issue 219 |
| 28/12/2026 | **Tout est natif dans l'app iPhone** : plus aucune page du site ne s'affiche dans l'app. Connexion, compte, page d'un membre, classement, textes, villes et sélections, espace gérant, Gestion, document et remplissage du Passeport, correction d'un passage, avis et propositions ont leur écran ou leur feuille. Un lien de fiche avec `?tampon=1` ou `?scan=1` ouvre la feuille du tampon et ne tamponne jamais seul. Le site garde la session, les règles et l'écriture : l'app passe par ses routes. Une adresse que l'app ne connaît pas propose Safari, jamais avec un jeton. Remplace les mentions « page du site dans le cadre natif » des lignes du 27 et du 28/12/2026 | demande du propriétaire : l'app doit être native partout | app iPhone, issue 219 |
| 28/12/2026 | **Bon présenté dans l'app** : écran natif. Le code vient d'une lecture privée d'un seul bon (`GET /api/me/bons/{id}/`), pour son membre et tant qu'il est à utiliser. Jamais enregistré sur l'appareil. Règles des bons inchangées | plus rapide au comptoir, dans le style de l'app | app iPhone, issue 219 |
| 28/12/2026 | **Passeport de l'app iPhone** : racine, journal, planche et bilans natifs ; document, remplissage et corrections : natifs aussi (voir « Tout est natif »). Ordre de la racine : ma ville, mes derniers passages, ma planche, mes quartiers, puis la semaine et le reste | ce que le membre vient voir d'abord ; aucune règle de points ne vit dans l'app | app iPhone, issue 219 |
| 28/12/2026 | **Boutique et bons natifs dans l'app iPhone** : le code d'un bon s'affiche dans un écran natif, tendu au comptoir. L'app le demande à l'ouverture (`GET /api/me/bons/{id}/`, au propriétaire connecté seulement), le garde en mémoire le temps de l'écran et le couvre dès qu'elle n'est plus devant. Aucun minuteur : Quentin a refusé le code « pendant 5 minutes ». Remplace « le code d'un bon reste une page du site » dans la décision sur la fiche native | présenter son bon sans quitter l'app, sans laisser traîner un code. Le portefeuille est natif en entier (solde, bons, relevé) | app iPhone, issue 219 |
| 28/12/2026 | **La Boutique de l'app iPhone est une vitrine** : un seul bon en tête (le premier qui expire), la série du mois en grand, puis les offres. « Présenter » ouvre un écran pour le comptoir, code d'abord, sans la barre et sans minuterie. « Je l'ai utilisé » se range à part, dans le détail du bon. Sans fond de carte, la liste prend l'écran de la Carte | l'envie d'abord, le code lisible à bout de bras | app iPhone |
| 28/12/2026 | **Carte de l'app iPhone** : notre fond cobalt, dessiné par MapLibre Native (gratuit, BSD-2-Clause), et non la carte d'Apple. Le style reste celui du site, une seule source : `src/lib/map-style.ts`. L'accord couvre cette dépendance seulement | garder la carte de la marque, en plein écran et au rythme du téléphone | app iPhone, issue 219 |
| 28/12/2026 | L'animation d'ouverture de l'app est gardée entière à chaque lancement, même quand la liste des cafés est prête avant elle : Quentin a refusé de la raccourcir | c'est l'entrée de la marque | app iPhone |
| 28/12/2026 | **Fiche native de l'iPhone** : dans l'ordre où l'on décide devant la porte (photo, nom, ouvert ou non, adresse, Y aller et Tamponner, bon valable ici), puis Infos, Les prix et Journal sous un sélecteur qui colle à la barre ; chaque vue garde sa position. Le code d'un bon (remplacé le même jour : écran natif, voir « Bon présenté dans l'app »), l'écriture d'un avis, le signalement, le blocage et la correction d'un passage restent des pages du site. Un membre connecté ne voit que les avis confirmés lisibles par le site : en cas de panne, aucun | décider vite, sans montrer un avis bloqué | app iPhone |
| 27/12/2026 | **V3 iPhone** : quatre onglets stables, Accueil, Carte, Passeport, Boutique, une pile par onglet ; le tampon jaune entre Carte et Passeport est une action, pas un onglet. Moi passe dans l'avatar, en haut à droite, à côté du signet À visiter. Haut des racines : ville, recherche ou solde. Le grain et sa transformation restent. Verre natif réservé aux commandes, avec une alternative lisible. Le site ne change pas de navigation, Android reste en pause, aucun envoi TestFlight sans son accord (issue 219) | retrouver ses repères et garder le contexte | app iPhone |
| 27/12/2026 | Le site est autonome et complet sur le web : aucune installation obligatoire, aucune fonction retirée pour pousser l'app. L'app gagne des parcours natifs, en priorité Explorer, la fiche et le retour, puis le tampon. Un seul service métier, les mêmes données, le même compte. Les écrans secondaires ne sont pas réécrits d'office : ils restent chargés depuis le site tant qu'un gain n'est pas observé (issue 219, contrat : `docs/api-mobile.md`) | l'app doit faire gagner des gestes et garder le contexte | site et app |
| 27/12/2026 | Boutique : sortie du lot 01 « Mauvaises habitudes », 12 stickers premium. Solo 75, puis Doppio 150, puis Turbo 300 woffees, achats successifs et tous conservés. En terrasse 120, Oat Couture 180, Sur mon ardoise 150, Moka rétro 120, Hors service 200, Décaf 250, Ça moud 160, La dernière 200, La chevalière 999, sans aucun avantage. Anciens prix et acquis inchangés. Lot 02 en réserve, hors vente, sans date ferme. Dessins et proposition de ChatGPT, oui donné à ChatGPT (« sortir mtnt le premier lot comme tu as dit ») puis confirmé à Claude le 27/12/2026 | donner de quoi dépenser ses woffees chaque mois | boutique, collection, issue 186 |
| 27/12/2026 | Retours du build 37 : dans Explorer, un membre qui a des visites voit d'abord les cafés où il va le plus (« Mes plus visités », par défaut) ; l'alphabet reste au choix et un invité ne change pas. Un sticker secret obtenu s'ouvre dans la même feuille de détail que les autres | retrouver ses adresses sans chercher ; personne ne devinait qu'on pouvait toucher le nom | Explorer, planche |
| 27/12/2026 | Bon à code comptoir : le membre peut le déclarer utilisé lui-même, depuis le bon (« Je l’ai utilisé », avec confirmation) ou après un tampon dans le café (le ticket pose la question). Un bon à code unique reste validé par le gérant. Délais, reprises, stock et woffees inchangés | le café encode ce code à sa caisse, personne ne pouvait marquer le bon et il restait « à utiliser » indéfiniment | portefeuille, ticket de tampon |
| 27/12/2026 | Profil public : les couronnes du comptoir se lisent en lignes (visuel, nom, adresse, chevron), plus en pastilles jaunes. Tasse couronnée pour tous les cafés, remplacée par le sticker officiel du partenaire tant que son offre est active. Ornement décoratif, rien de plus à collectionner, attribution des couronnes inchangée. Dessin de ChatGPT | les pastilles de largeurs différentes ressemblaient à des filtres | profil public, issue 183 |
| 26/12/2026 | Sticker « Rebonjour ! » (Habitudes, visible) : deux tampons confirmés sur place dans le même café le même jour, à 2 h d'écart au moins. 50 woffees une seule fois, et toujours une seule visite par café et par jour. « Tamponné » rouvre une feuille qui dit quand repasser. Proposition et dessin de ChatGPT | un retour le même jour ne donnait rien et ne disait pas pourquoi (retour de test) | stickers, fiche café, issue 177 |
| 26/12/2026 | Retours du build 36, suite : « Tamponné ! » et le départ d'un tour s'annoncent en popup, sticker secret plus grand, les visuels qui le méritent s'agrandissent au toucher, la feuille « Ma visite » ne demande que ses deux boutons (note et photo après le tampon). Tampon hors ligne : mis de côté | retours de testeurs | app et site |
| 26/12/2026 | « Moi » en trois vues : Aperçu, Adresses, Club. L'encart vers le passeport disparaît, tous les accès restent | voir ses stickers et ses passages dès l'ouverture | profil, issue 136 |
| 26/12/2026 | Fiche café : la barre garde l'action de visite tant que la rangée de la page n'est pas entièrement dégagée, puis montre deux sorties nommées. Tour de quartier : Retour · Carte · tampon · Passeport · Moi | tamponner sans chercher le bouton | navigation, issue 170 |
| 26/12/2026 | Retours du build 36 : mot de fin avec la mascotte en bas de l'accueil de l'app, « Nouveau café » en deux étapes pour ne pas défiler, poignée sur « Y aller avec… », retour dans la barre du bas du tour, cases de Moi cliquables. Logos officiels des apps d'itinéraire : à part | retours de testeurs | app et site |
| 25/12/2026 | Tampon central dans la barre du bas, entre Carte et Passeport : une action, pas un onglet. Le grain flottant reste | tamponner son passeport sans chercher la fiche | navigation, issue 135 |
| 25/12/2026 | Une issue fiable qui dit qu'il l'a validée chez ChatGPT vaut son accord : Claude la traite directement | ne pas valider deux fois | issues |
| 25/12/2026 | Bons, pour les nouvelles offres seulement : un bon actif par offre, valable 30 jours, 30 jours avant d'en reprendre un, pas de woffees rendus à l'expiration. Offres et bons existants inchangés. Migration additive autorisée en production | ne pas payer deux fois le même avantage | boutique |
| 25/12/2026 | Nom sous l'icône de l'iPhone : « Where's? ». Le nom sur l'App Store ne change pas | « Where's Coffee » s'affichait collé et coupé | app, prochain build |
| 25/12/2026 | Rappel 3 jours avant la fin d'un bon : désactivé par défaut, une seule fois par bon. Coupon Apple Wallet : plus tard | utile sans spam | app, issues 122 et 124 |
| 25/12/2026 | Pas maintenant : bon affiché 5 minutes au comptoir. Relevé des réponses d'IA remis à plus tard. Jours fériés : J-7 et J-1 suffisent, pas de passage le matin même | priorités | issues 123, 120, 117 |
| 25/12/2026 | Autonomie maximale : pas de revue ChatGPT systématique, revues par des agents indépendants, lots enchaînés, points non bloquants en issues, validations regroupées | Quentin ne sert plus d'intermédiaire | tout |
| 25/12/2026 | Aucun build TestFlight sans sa demande | ne pas envoyer pour tester | app |
| 24/12/2026 | **`main` protégée** : PR et tests obligatoires, sans deuxième personne. TestFlight par GitHub après son accord. Secrets Apple gardés jusqu'à un essai réussi | sécurité sans dépendre du Mac ; détail dans `docs/protections.md` | GitHub |
| 24/12/2026 | **Autonomie maximale** de Claude et ChatGPT pour le courant, le réversible et le gratuit. Liste des sujets qui demandent son accord : `AGENTS.md` | ne plus servir d'intermédiaire | tout le projet |
| 24/12/2026 | **GitHub est la source commune** de coordination. ChatGPT propose, audite et dessine ; Claude développe et publie | éviter doublons et contradictions | tout le projet |
| 24/12/2026 | **Gestion en discutant** plutôt qu'un back-office. La base de production est la seule source de vérité. Architecture prête pour MCP, non développé | gérer depuis l'iPhone, sans redéployer | données |
| 24/12/2026 | Opérations simples directes ; opérations sensibles sur les données avec confirmation, historique et annulation | rapidité sans risque | données |
| 24/12/2026 | Typographie harmonisée, sans nombre d'or appliqué partout ; captures avant publication | garder la personnalité | PR 89, non publiée |
| 24/12/2026 | Gestion en discutant : conception validée, développée par lots. Confirmation obligatoire pour publier un café ou modifier une fiche tenue par son gérant | gérer sans back-office complet ni perte | `docs/gestion.md` |
| 24/12/2026 | Horaires anciens après 90 jours, informations manquantes d'abord. Rapport le lundi à 9 h, heure belge | priorités de la semaine | lot 3 |
| 24/12/2026 | L'historique ne garde plus les textes des membres | vie privée | lot 0 |
| 25/12/2026 | Jours fériés : vérification automatique à J-7 et J-1. Seuls les horaires annoncés officiellement par les cafés sont enregistrés, avec leur source ; les autres restent « à confirmer ». Une fiche tenue par son gérant attend l'accord de Quentin | ne tromper personne | `cafe date` |
| 25/12/2026 | Lot 4 (stickers, quêtes, notifications) sans nouvelle table. Les limites des quartiers viendront à part, montrées sur une carte d'abord | pas de migration | `docs/gestion.md` |
| 25/12/2026 | Surveillance automatique des issues toutes les 15 minutes (quatre fois par jour le 24/12) quand le Mac est disponible, une issue fiable et autorisée au plus par passage | collaboration autonome | `AGENTS.md` |
| 24/12/2026 | « King du comptoir » ; la récompense est une couronne, la rubrique s'appelle « Mes couronnes ». Acquis et identifiants inchangés. Pas de lancement sans validation de la mécanique complète | valider avant d'activer | PR 85, non publiée |
| 24/12/2026 | Une proposition de membre n'est publiée que sur sa décision | maîtrise éditoriale | Éclaireurs |
| 24/12/2026 | Fusionner sur `main` vaut mise en ligne du site | ne pas valider deux fois | site, pas les stores |
| 24/12/2026 | Le Carré et Centre sont deux quartiers. Jamais de classement « au plus proche ». L'identifiant `centre-carre` reste au Carré | exactitude | Liège |
| 24/12/2026 | Scanner éteint, conservé | pas utile pour l'instant | site et app |
| 24/12/2026 | Pas d'AM/PM en français | respect de la langue | toutes les saisies |
| 24/12/2026 | Icône de l'app : le grain cobalt sur fond miel | lisibilité | app |
| 24/12/2026 | Images toujours compressées, qualité préservée | beau et rapide | photos |
| 24/12/2026 | Pas de spam de notifications | respect du membre | app |
| 24/12/2026 | Grain flottant et transformation de la barre : non négociables | identité | navigation |
| 24/12/2026 | Pastilles rondes, rien de présélectionné, ouvertures animées | confort | interface |
| 23/12/2026 | Aucune soumission à Apple sans son accord ; il teste lui-même avant | première publication | stores |
| 23/12/2026 | Il déclare avoir les droits sur les photos des cafés et fera son propre shooting | droits | photos |
| 23/12/2026 | Dépôt public | choix assumé | GitHub |
| 23/12/2026 | Un widget ou une alerte ne montre jamais un café fermé | utilité | app |
| 21/12/2026 | Chaque adresse d'une marque est un café distinct ; regroupement visuel seulement | ne pas faire baisser les compteurs | passeport, scores |
| 20/12/2026 | Charte riso : Crema, Cobalt, Tomate, Miel ; Bowlby One et Inter | identité | tout |

## À confirmer

Pas des décisions : ce que la refonte artistique de l'app iPhone dessine autrement que le tableau. La règle écrite vaut tant que Quentin n'a pas répondu.

| Décision en vigueur | Ce que fait la refonte |
|---|---|
| 27/12/2026, V3 iPhone : verre natif réservé aux commandes (détail dans `AGENTS.md`) | commandes flottantes en autocollants découpés, papier opaque, sans verre |
| 28/12/2026, Carte de l'app iPhone : le style reste celui du site, une seule source | fond, regroupements et nombres du site ; épingles des cafés propres à l'app, ajoutées par `scripts/map-style.mjs` |

## Remplacées

| Ancienne décision | Remplacée par |
|---|---|
| 22/12/2026 : l'app est une coque qui charge le site, chaque écran vient du site (une nouveauté web arrive dans l'app sans republier) | site autonome, parcours natifs prioritaires dans l'app, écrans secondaires encore chargés depuis le site (27/12/2026) |
| 20/12/2026 : aucune interface d'administration | page Gestion pour les propositions, puis gestion en discutant (24/12/2026) |
| 20/12/2026 : première charte, vert forêt, crème, orange et Fraunces | charte riso (20/12/2026) |
| Avant le 24/12/2026 : accord demandé à chaque mise en ligne | fusionner vaut mise en ligne, puis autonomie (24/12/2026) |
| Avant le 24/12/2026 : les fichiers `data/liege` alimentent la production | base de production seule source de vérité |
| 23/12/2026 : builds iPhone envoyés par GitHub à chaque fusion | envoi depuis le Mac, GitHub en secours (24/12/2026) |

**Ajouter une décision** : seulement ce que Quentin a dit, avec sa date, dans la PR qui l'applique. Une interprétation d'agent n'est pas une décision.
