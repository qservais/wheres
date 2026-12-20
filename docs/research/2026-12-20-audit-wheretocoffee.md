# Audit produit/UX : Where to Coffee (wheretocoffee.app)

Date : 20/12/2026 · Objet : concurrent et source d'inspiration pour Where's Coffee? (wheres.coffee) · Références internes : `docs/superpowers/specs/2026-12-20-wheres-coffee-v1-design.md`, plan V1 (Tasks 7-8).

Règle de lecture : on reprend des **mécaniques**, jamais leurs textes, visuels ou noms (badges, personas, programmes).

## Méthode et limites

- Pages publiques lues le 20/12/2026, **sans compte** et sans rien soumettre : accueil web, fiche café, landing, fiches App Store et Google Play.
- Les écrans réservés aux comptes (Rewards, Trails, journal, profil) redirigent vers l'accueil sans session. Leur fonctionnement a été déduit des textes d'interface présents dans le bundle JavaScript public (`https://wheretocoffee.app/assets/index-BUp7cyWf.js` et ses chunks chargés à la demande, par exemple `Rewards-*.js`, `CoffeeTrail-*.js`, `CoffeeWrapButton-*.js`, `JournalShareMenu-*.js`, `AdminNfcStampers-*.js`). C'est fiable pour les règles affichées, moins pour leur application côté serveur.
- Non vérifié : le rayon de l'enregistrement « sur place », le texte de la politique de confidentialité (page rendue en JS, non extraite) et le prix éventuel de la mise en avant des cafés.

## 1. Ce qu'ils font (factuel)

### Positionnement et périmètre
- Super-app du café philippin : cafés, grains, torréfacteurs, matériel, événements, emplois, fermes et « coffee people ». Catégories en tête d'accueil. Source : https://wheretocoffee.app/home
- Application iOS/Android (Lifestyle, 1K+ téléchargements sur Play, pas encore assez d'avis sur l'App Store), avec une web app SPA en parallèle. Développeur indépendant. Sources : https://apps.apple.com/us/app/where-to-coffee/id6764560380, https://play.google.com/store/apps/details?id=com.wheretocoffee.wtc
- La promesse tient en trois verbes : découvrir, gagner des récompenses à chaque consommation, tenir un journal. Source : fiches stores.

### Onboarding et géolocalisation
- Sur le web, une modale plein écran demande l'accès à la position **dès l'arrivée**, avant toute action. Elle justifie la demande par les cafés proches, la personnalisation et le check-in. Source : https://wheretocoffee.app/home (capture du 20/12)
- Sans position, le bloc « Près de moi » propose d'activer la localisation ou de poser une épingle sur la carte : une alternative manuelle existe.
- Un hook `useRealTimeLocation` figure dans le bundle. Un suivi continu est donc possible côté app, sans confirmation de notre part.
- Données déclarées sur l'App Store comme liées à l'identité : localisation, contact, contenu utilisateur, identifiants. Source : fiche App Store, section App Privacy.

### Découverte
- Accueil en rails horizontaux : cafés mis en avant (avec un marqueur « points x2 »), « Près de moi », « cafés partenaires avec récompenses » (chaque carte affiche le nombre de tampons requis et la récompense) et collections. Source : https://wheretocoffee.app/home
- Filtres rapides par usage et ambiance : spécialité, travail, local, grains locaux, pour-over, ouvert maintenant. Tags d'ambiance sur chaque carte. Source : idem.
- **Collections éditoriales thématiques** de 1 à 9 cafés : spécialité, travail, quartier, toit-terrasse, torréfié sur place, safe space, 100 % grains locaux, matcha, barista-propriétaire, jardin, « vaut le déplacement hors de la métropole ». Sources : https://wheretocoffee.app/home, https://www.wheretocoffee.com/
- **Randomizer** : un bouton qui tire un café au hasard, présenté comme le remède à la routine. Source : https://www.wheretocoffee.com/
- Carte avec marqueurs au logo du café, et vue carte accessible depuis la liste. Source : idem.

### Fiche café
- Modale par-dessus l'accueil : photo, statut ouvert jusqu'à telle heure, ville, nombre de journaux, revendication (« claim this shop »), boissons recommandées classées par la communauté, menu, journaux récents, **matériel** (machine, moulin, grains, torréfacteur), horaires, adresse, contact et signalement. Source : https://wheretocoffee.app/cafe/foam-coffee-quezon-ave
- Une **barre d'action collante en bas** porte le CTA principal de check-in, avec les boutons message et itinéraire. Source : idem.
- Le HTML serveur ne contient pour le SEO que le nom, l'adresse, les horaires et les cafés proches. Le reste est rendu en JS.

### Gamification (mécaniques observées)
- **Points de plateforme (WTC Points)**, d'après le barème du chunk `Rewards-*.js` :
  - premier check-in vérifié de la journée : +6, ou +10 avec la récompense réclamée ;
  - avis complet avec photo et note : +20 / +30 ;
  - tampon de fidélité : +30 ;
  - **visites suivantes au même café : points ×0,5** ;
  - les points s'échangent contre des avantages numériques ou en café, ou servent à des tirages au sort (gagnants annoncés sur Facebook).
- **Cafés mis en avant** : points ×2 et plafonds levés, jusqu'à 140 points par jour. Un écran admin de demandes de mise en avant existe (`FeatureCafeRequests`). Le caractère payant n'est pas confirmé.
- **Carte de fidélité universelle** : tampons par café (de 1 à 20) pour une boisson offerte, une réduction ou un « spin ». Tampons apposés par QR ou par **tags NFC au comptoir**, avec un délai entre deux tampons réglable par le café, désactivé par défaut pour permettre plusieurs achats d'affilée. Sources : https://wheretocoffee.app/home, chunk `AdminNfcStampers-*.js`, fiches stores.
- **Trails (parcours)** : suite d'étapes (cafés) sur la carte, avec distance et temps de marche entre étapes, pourcentage de progression et distance jusqu'au prochain arrêt. Un trail est terminé quand **chaque étape a une entrée de journal**. Les trails sont créés par des cafés, des contributeurs ou des « trail managers ». Chacun a un **classement (podium)** et une liste des finishers, et on peut le mettre en favori ou le partager. Notification `trail_completed`. Source : chunk `CoffeeTrail-*.js`.
- **Bilan annuel (Coffee Wrap 2026)**, actif de décembre à février : personas attribués d'après l'activité de l'année (explorateur de cafés, habitué fidèle, voyageur, pionnier de trails, conteur, collectionneur de grains, chasseur de tampons, bâtisseur de communauté, nomade au portable). Sources : notes de version sur les stores, chunk `CoffeeWrapButton-*.js`.
- **Journal** : photo, notes de dégustation, humeur, note sur 5 (café, service, ambiance) et recommandations. Les entrées peuvent être publiques et likées, et un éditeur de **carte de partage** les exporte en image : gabarits, stickers façon tampon postal, polices, couleurs. Sources : chunks `CoffeeWrapButton-*.js` et `JournalShareMenu-*.js`.
- **Social** : connexions entre utilisateurs (« CRM du café » : qui est où, notes sur les personnes), messagerie (bêta), communautés par café, flux « Cafe Vibes » d'avis avec photos, filtrables par roue des arômes. Sources : https://www.wheretocoffee.com/, chunk `CafeVibesPage-*.js`.
- **Avis géovérifiés** : seuls les visiteurs dont la présence a été vérifiée peuvent publier un avis. Source : https://www.wheretocoffee.com/

### Ton et identité
- Violet saturé (`theme-color #512DA8`), mascotte tasse kawaii, illustrations rondes et beaucoup d'emoji. Le ton est enjoué et communautaire, ancré dans l'anglais philippin. Plusieurs CTA et textes en capitales.

### Monétisation (observée ou probable)
- Outils côté cafés : tableau de bord, programme de fidélité propre, éditeur de carte, analytics de fidélité, commandes de grains par chat. Mise en avant (« featured ») avec bonus de points. Pas d'achat intégré déclaré sur les stores. Sources : fiches stores, noms de chunks admin.

## 2. Ce qui marche bien

1. **La progression se voit dans l'espace.** Le trail affiche pourcentage, prochain arrêt et minutes de marche : la découverte devient un petit itinéraire concret, pas un compteur abstrait.
2. **Les collections thématiques** (« torréfié sur place », « barista-propriétaire ») donnent des portes d'entrée par intention plutôt que par note. Elles sont peu coûteuses à éditer et fonctionnent pour le SEO.
3. **Le tirage au hasard** casse la routine en un tap. C'est la mécanique de découverte la moins chère qui soit.
4. **La barre d'action collante sur la fiche** rend le geste « je suis ici » évident sur mobile, là où il sert : dans la rue.
5. **Les faits de matériel** (machine, moulin, torréfacteur) parlent aux amateurs de spécialité et se vérifient, contrairement à une note.
6. **L'avis réservé aux visiteurs vérifiés** est un bon principe de confiance, à garder si nous ouvrons un jour les avis publics.
7. **Le bilan annuel** est un rituel de rétention saisonnier qui recycle des données déjà collectées.
8. **La carte de partage générée** transforme une visite en contenu social sans effort.
9. **La décote des visites répétées (×0,5)** montre qu'ils ont eux-mêmes vu le risque du « farming » au même endroit.

## 3. Ce qui ne colle pas à nos principes (et pourquoi)

| Mécanique | Principe heurté | Pourquoi |
|---|---|---|
| Points par check-in quotidien, tampons de fidélité par achat, NFC au comptoir sans délai par défaut | Récompenser la découverte, jamais la consommation répétée ; aucune récompense monétaire | Le moteur de la boucle est l'achat. Même décotées, les visites répétées rapportent toujours. |
| Points échangeables contre boissons, réductions, tirages | Aucune récompense monétaire ; coupons et avantages exclus de la V1 | C'est un programme de fidélité, pas un passeport. |
| +20/+30 points pour un avis photo + note | Ne jamais récompenser une note | Payer l'avis biaise les notes et pousse au volume. |
| Cafés mis en avant : points ×2 et plafonds levés | Pas de classement sponsorisé, indépendance éditoriale | L'incitation est orientée par une relation commerciale. |
| Modale de localisation à l'arrivée, hook de position temps réel, « voir qui est à quel café » | Pas de géoloc continue ; géoloc sur action volontaire et ponctuelle | Demande prématurée, et exposition de la présence d'autrui. |
| Journaux publics et likés, flux communautaire | Notes privées par défaut | Chez eux, le public semble être l'usage normal. Chez nous, le privé est le défaut. |
| Podium par trail | Pas de compétition sur le volume | Un classement récompense la vitesse et la quantité. S'il vient en P1 (prévu par la spec), il doit être opt-in et compter des cafés distincts. |
| Personas « habitué fidèle » ou « chasseur de tampons » dans le bilan annuel | Ne pas valoriser la répétition | Ces profils célèbrent la consommation répétée. |
| Mascotte kawaii, emoji, capitales | « Pas de look de jeu pour enfants » | Ce ton s'oppose à notre identité éditoriale (vert forêt, serif). |
| Super-app (emplois, fermes, matériel, messagerie) | Guide éditorial focalisé | Dispersion. Rien à reprendre en V1. |

**Collision de nom à trancher** : leur bilan annuel utilise un persona appelé « Coffee Traveller », soit exactement le nom d'un de nos badges V1 (issu du brief). Pour respecter « ne copier aucun nom » et éviter toute confusion, il faut décider avant la mise en ligne de garder ce libellé ou d'en choisir un autre. La règle (≥ 5 villes) ne change pas. **Décision à prendre par Quentin.**

## 4. Recommandations pour wheres.coffee

### V1 (peu coûteux, compatible P0, à faire maintenant)

**V1-1. « Prochain tampon » visible partout où l'on choisit un café.**
- *Changement* : sur la page ville, un bandeau pour les connectés : « Liège : 7/12, encore 5 cafés pour compléter la ville ». Sur la carte et dans la liste d'Explorer, les cafés déjà visités portent un petit tampon W et un filtre « Pas encore visités ». Sur la fiche, la ligne « Ce café compte pour : Liège 7/12 · Pépites 2/5 ». Les données viennent de `evaluateBadges().progress`, déjà prévu en Task 8, donc rien de nouveau en base.
- *Impact attendu* : la progression guide le choix du prochain café, et la gamification sert la découverte au lieu d'être un écran à part.

**V1-2. Barre collante « Consigner ma visite » sur la fiche café (mobile).**
- *Changement* : un CTA principal fixé en bas de `CafeActions.tsx`, accompagné du favori et de l'itinéraire. Le tap ouvre la feuille de visite. La case « Confirmer avec ma position (non enregistrée) » est décochée par défaut. Cochée, elle lance une seule lecture `getCurrentPosition` : aucun `watchPosition`, et pas de demande de position à l'arrivée sur le site.
- *Impact attendu* : plus de visites consignées sur place, avec un consentement à la position explicite, ponctuel et compréhensible.

**V1-3. « Un café au hasard » orienté découverte.**
- *Changement* : un bouton sur la page ville qui tire un café publié de la ville. Pour un connecté, le tirage se fait **parmi les cafés non visités**. Si tout est visité, il affiche « Ville complète » et propose une autre ville. Fonction pure `pickRandomUnvisited(cafes, visitedIds)` avec un test unitaire.
- *Impact attendu* : un levier de découverte pour un coût minimal, qui nourrit directement Local Legend.

**V1-4. Règle anti-répétition écrite dans `BADGE_RULES` et testée.**
- *Changement* : ajouter à la v1 un invariant documenté : aucun badge, compteur ni progression ne dépend du nombre de visites d'un même café, ni d'une note ou d'un avis. Côté historique, limiter à une visite par café et par jour pour un même utilisateur : le doublon est fusionné, pas refusé avec une erreur. Tests à ajouter en Task 7-8 :
  - 10 visites d'un café en un mois ne changent aucune progression ;
  - deux visites le même jour donnent une seule entrée ;
  - une visite avec une note privée produit exactement les mêmes badges qu'une visite sans note.
- *Impact attendu* : le principe devient une garantie vérifiée par les tests, au lieu d'une intention.

**V1-5. Collections éditoriales « par intention » comme portes d'entrée.**
- *Changement* : 3 à 4 collections sur Liège en plus de `hidden-gems`, par exemple « torréfie sur place », « pour travailler au calme », « filtre et méthodes douces ». Elles reposent sur la table de collections éditoriales déjà prévue pour Hidden Gems. Chaque collection est une section de la page ville (SSR, indexable seulement si elle compte ≥ 3 cafés publiés). Pour un connecté, la progression perso X/N s'affiche, **sans badge** en V1 : les badges par collection relèvent des défis P1. Les critères doivent être des faits sourcés (`FieldSource`), jamais une note.
- *Impact attendu* : des parcours de découverte par envie, des pages longue traîne pour le SEO, et une base prête pour les défis P1.

**V1-6. Bloc « Café et matériel » sur la fiche.**
- *Changement* : champs facultatifs torréfacteur, machine et méthodes (espresso, filtre, cold brew), avec source et date par champ. Un champ vide affiche « Non renseigné ». Le propriétaire peut les proposer, avec modération.
- *Impact attendu* : des fiches plus utiles aux amateurs, des faits vérifiables et un critère pour les collections V1-5.

### P1 (après lancement)

**P1-1. Parcours de ville (défis à étapes).**
- *Changement* : un parcours éditorial de 3 à 5 cafés proches, avec la distance à pied entre étapes calculée sur nos coordonnées et un ordre conseillé. Il est terminé quand toutes les étapes sont visitées, en déclaré ou en confirmé, sans journal obligatoire. Récompense : un tampon de parcours dans le passeport. **Pas de podium ni de chrono.** Un même parcours ne se « termine » qu'une fois.
- *Impact attendu* : une sortie café clé en main, un usage week-end ou touriste, et des pages parcours indexables.

**P1-2. Bilan de l'année, privé par défaut.**
- *Changement* : en décembre, une page `/passport/bilan-2027` calculée sur le passeport : cafés distincts, villes, premier et dernier café découverts, collection la plus avancée. Les profils proposés ne parlent que de découverte (jamais « habitué » ni « fidèle »). Le partage est opt-in, via une image générée sans notes ni position.
- *Impact attendu* : un pic de retour saisonnier et du partage organique.

**P1-3. Carte de partage d'un tampon ou d'une ville complétée.**
- *Changement* : une image générée côté serveur (OG dynamique) avec le nom du café ou de la ville et le tampon W. Elle n'inclut jamais la note privée ni la photo privée. L'action est explicite, depuis le passeport.
- *Impact attendu* : de l'acquisition par le partage, sans rien exposer par défaut.

**P1-4. Avis publics réservés aux visites confirmées.**
- *Changement* : si des avis publics s'ouvrent, seule une visite confirmée (≤ 150 m) permet de publier. L'avis ne rapporte ni badge ni progression, et le propriétaire ne peut pas y toucher, comme le prévoit déjà la spec.
- *Impact attendu* : une confiance comparable à leur promesse de vérification, sans incitation à noter.

**P1-5. Classement d'explorateurs (si maintenu en P1).**
- *Changement* : opt-in, sous pseudonyme, par ville, sur le **nombre de cafés distincts** et de parcours terminés. Remise à zéro saisonnière. Aucune position ni horodatage précis exposé.
- *Impact attendu* : une émulation légère pour les plus actifs, sans récompenser la fréquence.

### À ne pas reprendre
Points ou tampons par achat, fidélité NFC, échange contre avantages, bonus de points pour les cafés mis en avant, localisation demandée à l'arrivée ou suivie en continu, « qui est à quel café », journaux publics par défaut, mascotte et ton enfantin.
