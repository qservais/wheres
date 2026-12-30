# Accueil dynamique, multiville et sélections : conception

30/12/2026. Demande de Quentin du même jour, avec le dossier de maquettes préparé avec ChatGPT (direction artistique et principes fonctionnels validés). Mission de référence : #219.

**Aucune fusion, mise en production ou distribution TestFlight sans l'accord explicite de Quentin.** Le chantier n'est pas déclaré terminé avant la revue artistique indépendante de ChatGPT et le traitement de ses remarques.

## 1. But

Un seul Accueil, sur iPhone, web mobile et bureau, dont la une change selon le contexte. Il est servi par les mêmes règles sur les trois supports et il fonctionne dans n'importe quelle ville publiée.

**Réussi si**
- l'invité comprend le guide, voit une adresse et sait gagner son premier tampon, sans compte ni position ;
- le membre qui a une habitude fiable la retrouve, avec « Un peu différent » et « Surprends-moi » ;
- le voyageur arrive dans une ville sans que Liège réapparaisse ;
- la rédaction change et programme une sélection sans développeur, et l'Accueil se renouvelle sans elle.

**Hors périmètre** : ouvrir de vraies villes, modifier les règles de woffees ou de stickers, éditer les sélections depuis l'app, le natif Android (PR 230).

## 2. Écarts constatés (révision `bfd8b47`)

- L'Accueil du site est une page de présentation centrée sur Liège. Celui de l'iPhone est un catalogue.
- Absents de l'app : « Comme d'hab ? » et ses envies, « À deux pas », les tris du catalogue, « Un café au hasard ». Les réglages des deux premiers y existent sans effet.
- `liege` est écrit en dur : `index.astro`, `passport.astro`, `boutique.astro`, `passport/remplir.astro`, `AppFooter.astro`, `[ville]/index.astro` ; côté iOS `ExploreView`, `HomePage`, `HomeHeroes`, `CityView`, `LivretPages`, `MapCanvas`, `CafeShapes`. L'app garde un seul fichier de cache pour toutes les villes.
- La Gestion n'a qu'un module et son entrée y renvoie directement.

## 3. La ville

- Migration `0023`, additive : `cities.timezone` (`Europe/Brussels` par défaut) et la table `selections`.
- `src/lib/ville.ts` choisit la ville consultée : `?ville=` valide, puis (membre seulement) le cookie `wc_ville`, puis la seule ville publiée, sinon la première dans l'ordre du guide. Pour un invité, le serveur ne lit aucun cookie : un petit script en tête de page reprend son dernier choix en allant vers `?ville=`. La règle de cache de `AGENTS.md` tient.
- `?ville=` vaut pour l'Accueil, Explorer et la carte. L'adresse canonique ne change pas.
- `GET /api/villes.json`, public : identifiant, nom, pays, centre, fuseau, nombre de cafés, timbre, plan. Seulement les villes publiées qui ont un café.
- Le sélecteur n'apparaît qu'à partir de deux villes. Il montre le pays. La position du téléphone peut proposer un changement, jamais l'imposer.
- Tout ce qui est mémorisé l'est par ville : listes, dates, filtres, cadrage de carte. Une réponse arrivée en retard pour une autre ville est jetée. Un quartier s'identifie par sa ville et son nom.

## 4. La une

`src/lib/une.ts`, sans accès à la base, testé seul. Première situation vraie :

| Ordre | Une | Condition |
|---|---|---|
| 1 | Escale | ville choisie pour la première fois (`&escale`, retiré de l'adresse après affichage) |
| 2 | Dans ton carnet | visite confirmée dans cette ville depuis moins de 120 minutes |
| 3 | Comme d'hab ? | membre, réglage actif, habitude fiable selon `habitudes.ts` |
| 4 | Magazine | tous les autres cas |

- « À deux pas » se calcule sur l'appareil après « Autour de moi », avec les règles de `pres.ts` (300 m, 5 minutes, bon d'abord). Aucune position n'est envoyée.
- Magazine : une adresse par jour et par ville, stable au rafraîchissement, avec photo, ouverte ce jour-là, non visitée pour un membre, et un angle vérifiable. Le numéro est celui de la semaine.
- Sous la une, un seul rappel : bon proche de l'échéance, sinon objectif du Passeport, sinon premier tampon. Le sticker visé est montré en couleurs, comme sur la maquette.
- Puis la sélection, un quartier, « Tous les cafés », « Un café au hasard » et « Remonter à la une ». Une rubrique sans contenu disparaît. Une adresse n'apparaît qu'une fois sur la page.

**Vocabulaire.** Les maquettes validées par Quentin disent « Dans ton carnet », « Découvrir le carnet » et « pour ton carnet ». Sa demande du 30/12 prévaut sur la règle « passeport, jamais carnet » : ces textes de l'Accueil les reprennent, et eux seuls. `vocabulaire.spec.ts` reçoit la liste exacte de ces phrases, partout ailleurs le mot reste refusé. Le conflit est signalé dans le dossier de revue.

**Mouvement.** Au changement d'idée, la ville, le cadre et la barre restent immobiles. La photo, le motif et la pose du grain changent ensemble, avec un fondu court et un mouvement discret, comme le demande le dossier : jamais un fondu seul, donc la règle du projet tient. « Réduire les animations » remplace l'image sans mouvement.

## 5. Les sélections

- **Automatique** : thèmes tirés des étiquettes des fiches, trois cafés admissibles et deux photos au moins, rotation chaque semaine. On évite l'adresse de la une et les répétitions d'enseigne et de quartier.
- **Table `selections`** : ville, thème (vide pour un dossier libre), titre (36 caractères), introduction, adresses épinglées et écartées, mise en avant, statut (`draft`, `published`, `withdrawn`), début, fin, auteur.
- **Heures** : saisies à l'heure de la ville, gardées en instants. Début inclus, fin exclue. Une heure qui n'existe pas est refusée, une heure ambiguë demande un choix.
- **Chevauchement** dans une même ville : refusé, avec les dates de l'autre sélection et un décalage proposé.
- **Lecture** : chaque fiche est revérifiée. Il reste trois adresses : dossier. Deux : deux liens directs. Moins : retour à l'automatique, sinon rubrique masquée. Le cache expire au plus tard à la prochaine borne.
- **Liens** : une sélection automatique mène à la page de thème existante, qui commence alors par les deux adresses montrées (`?dabord=`, adresse canonique inchangée). Une sélection modifiée a sa page (`/fr/{pays}/{ville}/selections/{id}/`, non indexée), qui montre exactement la liste retenue.
- **Gestion** : module « Sélections » à côté de « Propositions », ouvert par `requireAdmin`. Brouillon, aperçu avant, pendant et après, publier, programmer, retirer, dupliquer, historique dans `audit_log`.
- **Place** : sous l'objectif, ou juste sous la une si elle est mise en avant. Jamais avant un choix personnel, une visite confirmée ou un bon.

## 6. Contrat de l'app

- `GET /api/accueil/{ville}.json`, public : numéro, candidats du magazine et leur angle, sélection et date d'expiration, quartier.
- `GET /api/me/accueil/?ville=`, privé, jamais en cache : la une, les envies, le rappel, la liste « À deux pas », les réglages.
- `GET /api/cafes.json` : `likes` et `visites` en plus, pour les tris déjà publics sur le site.
- Champs ajoutés, aucun retiré. `docs/api-mobile.md` suit.

## 7. Lots

1. Villes, une, sélections, contrat, villes fictives de test (base locale et CI seulement).
2. Gestion des sélections.
3. Accueil web mobile et bureau, en-tête bureau.
4. Accueil iPhone, compilé et regardé sur le Mac.
5. Tris, hasard, carte, références à Liège, mouvements, harmonisation.

Après chaque lot : rendus réels comparés aux maquettes, revue par un agent qui n'a pas écrit le code, corrections, puis lot suivant.

## 8. Essais

La matrice du dossier : invité sans position ; membre sans routine puis éligible ; quatre combinaisons des réglages ; 300 m des deux côtés, position périmée, café fermé, bon prioritaire ; Liège, Namur, Maastricht et retour, avec une réponse hors ordre ; visite répétée ; retour de fiche ; carte filtrée ; petit et grand écran, très grand texte, VoiceOver, animations réduites. Pour les sélections : avant, au début, à la fin et après, collision, changement d'heure, compte sans droits, ville trop petite.

Namur et Maastricht de test portent des cafés inventés. Ils n'existent jamais en production.

## 9. Retour arrière

La migration n'ajoute que des colonnes et une table : l'ancien code l'ignore. Revenir au commit précédent suffit pour le site. Les builds iPhone déjà installés lisent toujours les mêmes champs.
