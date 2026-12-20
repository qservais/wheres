# Where's Coffee? — refonte « L'affiche » et woffees

Date : 20 décembre 2026. Complète `2026-12-20-wheres-coffee-v1-design.md`.

## Pourquoi

Quentin trouve le site trop simple, trop « IA » et pas assez dynamique. Il veut un vrai média du café, pas un site d'info, avec une gamification plus poussée : monnaie, profil, classement, et plus tard une boutique d'offres des cafés.

## Décisions de Quentin (modal du 20/12)

- Direction visuelle : **C · L'affiche**. Typo condensée géante, grille stricte à filets fins, photos plein cadre. Références : [Minifundi](https://www.lapa.ninja/post/minifundi/) et [UnD NY](https://www.lapa.ninja/post/und-ny/).
- Monnaie : **woffees**.
- Classement : seules les **visites confirmées sur place** (à moins de 150 m) comptent. Une visite déclarée reçoit un message chaleureux, par exemple : « Bien joué ! Repassez sur place pour qu'elle compte au classement. »
- Profil : **privé par défaut, public au choix**. Seuls les profils publics apparaissent au classement. Notes et photos de visite restent toujours privées.
- **Like d'un café sans compte.**
- Boutique d'échange : les cafés y proposeront plus tard des offres contre des woffees.
- Aucune admin : tout se gère par les scripts `scripts/ops/*`, que lance Claude.
- Aucun texte « développeur » visible : pas de dates de consultation, de « selon X », de mention de méthode ou de vie privée hors des pages légales. Les sources sont repliées en bas des fiches.

## Design « L'affiche »

- Typo : Anton (titres, capitales, très grands corps) + Inter (texte). Fraunces sort du site public, le logo 6C reste tel quel.
- Couleurs : papier `#EFEAE0`, encre `#141410`, orange `#D45C1B` pour les actions, vert forêt `#143D25` pour la marque et le passeport. Contraste AA partout ; l'orange ne porte que du texte encre ou du grand texte.
- Grille : filets de 1 px couleur encre, cellules carrées, photos plein cadre sans coins arrondis. Mobile d'abord, de 360 à 430 px de large.
- Dynamique : transitions entre pages (View Transitions), apparitions au défilement, bandeau défilant des cafés, états appuyé et survol nets, explosion de cœurs au like, tampon animé à la visite. Tout respecte `prefers-reduced-motion`.
- La photo d'abord : chaque fiche et chaque carte s'ouvrent sur la photo du café (`cafe_media`). Sans photo, un aplat typographique (nom du café en Anton sur couleur), jamais une image vide.
- Badges et passeport dans l'esprit carnet de voyage, comme Quentin l'a demandé : timbres-poste à bords dentelés, tampons encrés de travers avec date et ville, cachets ronds ou ovales, texture d'encre. Les badges sont des SVG, une couleur par famille.

## Woffees

Le solde est la somme d'un journal en ajout seul, la table `woffee_ledger`.

| Événement | Woffees |
|---|---|
| Première visite confirmée d'un café | +30 |
| Nouvelle visite confirmée du même café, un autre jour | +10 |
| Visite déclarée (non confirmée) | +5 |
| Badge obtenu | +50 |
| Échange d'une offre | − coût de l'offre |
| Suppression d'une visite | annule ses woffees |

Ces montants sont une proposition de Claude, réglables dans une seule constante. Une visite rapporte au plus une fois par café et par jour. Un like ne rapporte rien, pour éviter la triche.

## Like sans compte

- Table `cafe_likes(cafe_id, voter, created_at)`, une ligne par votant. `voter` vaut `u:<userId>` pour un membre connecté, sinon `a:<hash>` d'un identifiant aléatoire stocké dans un cookie httpOnly d'un an, posé seulement au clic.
- Le like est un interrupteur (aimer / ne plus aimer). Le compteur s'affiche sur la fiche et les cartes. Limite de débit par IP.
- La politique de confidentialité mentionne ce cookie.

## Profil public et classement

- `user.handle` (pseudo unique, 3 à 24 caractères, minuscules, chiffres et tirets) et `user.profile_public` (faux par défaut), réglables sur la page profil.
- Profil public `/fr/membres/{handle}/` : pseudo, nombre de cafés confirmés, villes complétées, badges, tampons (noms des cafés, sans date). Profil privé : réponse 404.
- Classement `/fr/classement/`, au global et par ville : rang par nombre de cafés distincts confirmés, puis par woffees. Une ligne « Vous » s'affiche pour le membre connecté, même si son profil est privé, avec une invitation à le rendre public.

## Boutique

- Tables `offers` (café, titre, description, coût en woffees, stock, dates, statut) et `redemptions` (offre, membre, code court, date de création, date d'utilisation).
- Page `/fr/boutique/` : les offres actives. Sans offre, elle explique le principe (« Les cafés partenaires arrivent ») et affiche le solde du membre.
- Échange : le membre dépense ses woffees et reçoit un code à montrer au comptoir. Le gérant valide le code dans son espace propriétaire. Un code ne sert qu'une fois.
- Les offres sont créées par le script ops `create-offer`, sans admin.

## Badges à collectionner (demande de Quentin du 20/12)

Chaque ville a sa planche de timbres. Les badges sont des timbres de la ville, qui progressent par paliers. Seuls les cafés distincts comptent (règle actuelle) ; le palier final demande des visites confirmées.

- **Timbre de ville**, en paliers bronze, argent, or puis « Local Legend » : 5 cafés, 10 cafés, la moitié de la sélection, toute la sélection. Il porte une illustration propre à la ville (Perron et Montagne de Bueren pour Liège). Un badge `local-legend:<ville>` existe déjà, il devient le dernier palier.
- **Timbres de quartier** : tous les cafés d'un quartier (Carré, Outremeuse, Guillemins, Saint-Paul…). Le quartier est déduit des coordonnées ou ajouté dans les données.
- **Timbres thématiques par ville** : tous les torréfacteurs, toutes les adresses brunch, tous les comptoirs à matcha (à partir des tags existants).
- **Timbres transversaux** (existants) : First Sip, Coffee Traveller (5 villes), Hidden Gems, Espresso Explorer (50 cafés).
- Le passeport montre la planche entière : timbres obtenus en couleur, timbres à venir en gris, chacun avec sa progression (« Outremeuse 2/4 »). Chaque timbre obtenu rapporte +50 woffees.
- Quand une ville est complétée : écran plein, tampon animé, carte à partager (image OG générée).

## Après la visite, et les habitués façon Strava (demande de Quentin du 20/12)

- **Une fois la visite du jour consignée, le bouton « J'y suis allé » disparaît.** À sa place, un état tamponné : « Tamponné aujourd'hui ✓ » (ou « Visite déclarée · repassez sur place » si elle n'est pas confirmée, avec un bouton « Confirmer sur place » qui relance la position). Le lendemain, le bouton revient sous la forme « J'y suis retourné ». Le bouton « À visiter » disparaît dès qu'un café a été visité.
- **Classement par café, comme les segments Strava** : sur chaque fiche, une section « Les habitués » classe les membres au profil public par nombre de **jours distincts de visite confirmée** dans ce café. Le n°1 porte la **Couronne du comptoir** (l'équivalent du KOM). Elle s'affiche sur son profil public et sur la fiche (« Couronne : @lea »). Elle se perd si quelqu'un le dépasse, et l'égalité revient au premier arrivé à ce nombre.
- Le membre connecté voit son propre rang dans ce café (« Vous : 3 visites · 4e »), même avec un profil privé, et une invitation à le rendre public.
- Gagner une couronne rapporte +20 woffees une seule fois par café. Elle ne se reprend pas si on la perd.

## La carte et la devanture (demande de Quentin du 20/12)

- Chaque fiche affiche **la carte** du café : sections, articles, et le prix quand une source datée le donne. Les données viennent de `data/liege/menus.json`, alimenté uniquement par des sources officielles (site, Instagram, Facebook, plateformes de livraison). Un lien « Voir la carte complète » mène à la source. Rien n'est inventé. Le gérant pourra mettre sa carte à jour depuis son espace (prévu, pas encore construit).
- La photo de couverture d'une fiche est **la devanture**, l'enseigne vue de la rue, avec l'enseigne lisible. Les photos de boissons et de salle viennent ensuite dans la galerie.

## Avis des membres (décisions du 20/12)

- **Qui** : un membre connecté qui a au moins une visite confirmée sur place (position ou scan) de ce café. Chaque avis porte la mention « Visite vérifiée ». Une phrase sur les pages légales explique cette vérification, comme le demande la directive Omnibus (UE 2019/2161).
- **Forme** : un texte de 280 caractères maximum, plus des tags à cocher (bon espresso, filtre, calme pour travailler, brunch, terrasse, accueil, wifi…). Pas d'étoiles ni de moyenne. Un avis par membre et par café, qu'il peut modifier ou supprimer.
- **Modération** : publication immédiate. Un filtre automatique refuse les liens, les e-mails, les numéros et une liste de mots injurieux. Le bouton « Signaler » est ouvert à tous, avec une limite de débit. À partir d'un signalement, l'avis est masqué et part en file ops (`list-reports` / `decide-report`, décision par Claude sur demande de Quentin). Le gérant peut répondre une fois, publiquement, depuis son espace.
- **Woffees** : +15 pour le premier avis d'un café par un membre, annulé si l'avis est supprimé ou retiré.
- **Affichage** : la fiche montre les avis les plus récents, le pseudo et le lien du profil s'il est public (sinon « Membre »), et les tags les plus cités sous forme de compteurs. Le profil public liste les avis du membre.
- **RGPD** : les avis figurent dans l'export de compte. À la suppression du compte, ils sont supprimés.

## Scan en magasin (décision du 20/12 : QR fixe + position, maintenant)

- Chaque café a un QR code imprimable, généré par le script ops `qr-cafe`. Il produit un PDF ou un SVG au format chevalet A6, dans le design « L'affiche », avec le logo et le nom du café.
- Le QR pointe vers `https://wheres.coffee/fr/belgique/liege/<slug>/?scan=1`. Le scan ouvre la fiche et propose tout de suite « Tamponner mon passeport ».
- La visite est confirmée si la position est à moins de 150 m (même règle qu'aujourd'hui). Sans position, elle reste déclarée et affiche le message « Repassez sur place pour qu'elle compte ».
- Le paramètre `scan=1` ne confirme rien à lui seul : seule la position compte. Un visiteur sans compte est invité à se connecter, puis revient sur la fiche avec la visite déjà préparée.
- Plus tard, pour les cafés partenaires : un QR qui change toutes les 30 s, affiché dans l'espace du gérant.

## Hors périmètre

Paiement réel, offres créées par les cafés eux-mêmes, notifications push, commentaires publics.

## Passe UX et animation (retours de Quentin du 20/12, soir)

- **Crédits photo** : ils sortent de dessous les photos et vont uniquement dans le volet « Sources et crédits » de la fiche. Aucun crédit sur les cartes, l'accueil ni la page ville. La mention légale (photos appartenant aux cafés, retrait sur demande) reste dans ce volet et dans les mentions légales.
- **Barre d'actions du bas** : aujourd'hui, la barre « À visiter / J'y suis allé » est empilée sur la barre d'onglets, avec deux rangées de bordures épaisses. Il faut repenser ces deux barres comme un seul ensemble cohérent.
- **En-tête collant sur mobile**, compact au défilement.
- **Animation et micro-interactions partout**, sans tomber dans les signes de design IA listés plus bas :
  - pulsation pour confirmer une action ;
  - un élément qui s'agrandit sur place plutôt que d'ouvrir autre chose ;
  - icônes qui se remplacent en fondu avec un flou ;
  - effet élastique en bout de défilement ;
  - révélations par masque ;
  - mettre en scène l'élément sur lequel on agit ;
  - loi de Fitts (cibles proches du pouce, de 44 px au moins) ;
  - loi de Hick (moins de choix à la fois) ;
  - seuil de Doherty (réponse en moins de 400 ms, interface optimiste).
- **À éviter** (« 20 signes qu'un design est fait par IA ») :
  - flèches sur chaque bouton ;
  - petits points entre les mots (« CAFÉ · LIÈGE ») ;
  - surtitres en série ;
  - un mot en italique dans le titre ;
  - icônes étincelles ;
  - tout mettre dans des cartes ;
  - le mot « calme » ou « quiet » ;
  - sections numérotées ;
  - points verts qui pulsent ;
  - halos flous ;
  - Instrument Serif ;
  - bordure gauche colorée ;
  - trois cartes à icône en rangée ;
  - pastilles au-dessus du titre ;
  - le mot « vrai » ou « real » ;
  - chiffres inventés ;
  - phrases de deux mots ;
  - sections qui apparaissent en fondu au défilement ;
  - effet de trame (dithering).
  
  Le papier crème reste : c'est le support de la marque, assumé (papier quadrillé, scotch).
- **La carte** : il doit être évident que chaque section se déplie (chevron qui tourne, nombre d'articles, ligne touchable entière). Le dépliage est animé avec une hauteur interpolée.

## Le passeport comme un vrai carnet (demande de Quentin du 20/12, soir)

Référence : un passeport ouvert sur deux pages, en papier vieilli, avec des cadres fins. Image dans `/private/tmp/claude-501/s/618403165218/scratchpad/inspi-passeport.jpg`.
- **Page d'identité (à gauche)** :
  - champs numérotés en typo machine à écrire : 1. Prénom, 2. Nom, 3. Ville de résidence (la ville la plus visitée, sinon Liège), 4. Pseudo ;
  - la photo du compte Google (`user.image`, page privée) agrafée avec deux œillets, avec le monogramme W en repli ;
  - un carré orange « Délivré par Where's Coffee? » écrit à la verticale ;
  - « Valable jusqu'au » : « toujours » ;
  - « Collection » : la progression des stickers ;
  - le n° de membre ;
  - la signature du titulaire en police manuscrite sur une ligne pointillée ;
  - un tampon violet « validé » avec la date d'inscription ;
  - la ligne lisible par machine en pied de page.
- **Page de collection (à droite)** : « Identifications récentes », une grille de cases où les stickers et timbres gagnés sont collés, chacun un peu de travers, avec un coin qui se décolle de temps en temps ; les cases vides restent tracées.
- **Pages suivantes** : les visas de ville (tampons encrés), puis le journal des visites et le relevé de woffees, toujours dans le même papier.
- **Mobile** : une seule page à la fois, avec un balayage horizontal (scroll-snap) entre les pages, un indicateur de page, une légère courbure ou une ombre de reliure, et une animation de tourne de page coupée sous mouvement réduit. Sur ordinateur, deux pages côte à côte, comme un carnet ouvert.
- **Matière** : papier rosé ou crème vieilli, grain, taches légères, bords un peu usés, cadres d'un filet de 1 px. Rien n'est inventé : chaque champ vient du compte ou des visites.

## Nouvelle direction : riso, mascotte, mélange de lettres (20 décembre 2026, retours de Quentin)

Retours sur le logo et le site, de Quentin et de deux proches :
- On abandonne le W comme symbole : il rappelle le logo Walkman.
- Le duo vert forêt et crème fait « Tom&Co / Forestia » et paraît terne. Il faut du peps, et une identité qui se décline en saveurs.

Direction retenue, encore à valider sur une planche :
- **Logo** : un mélange façon « BASEMENT Bakery », une grotesk large et grasse avec un mot écrit à la main au feutre qui la chevauche. Le picto est un grain de café explorateur dessiné au trait (façon BOHNE), qui sert de mascotte, d'icône d'app et de stickers en plusieurs poses.
- **Palette riso** : fond crème papier, rouge tomate, bleu cobalt, jaune, rose, vert foncé pour les fonds sombres, et encre noire. Texture de grain, léger décalage entre les couleurs.
- **Illustrations** : trait de feutre cobalt avec des aplats décalés ; scènes de café (moka, nappe à carreaux, personnages assis).
- **Typo display** : des capitales en blocs très gras pour les affiches, des caractères ronds et rebondis pour les accents.

Une fois la planche validée, le site passe dans cette direction : les jetons de `tokens.css`, les fichiers `/brand`, les stickers et le passeport. Les illustrations sont dessinées en SVG et ne passent jamais pour des photos. Image de référence : `scratchpad/inspi-riso.jpg`.
