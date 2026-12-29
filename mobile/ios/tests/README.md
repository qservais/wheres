# App iPhone native : vérifier

Tous les écrans de la V3 sont natifs (décision du 28/12/2026). Une webview cachée porte la session et relaie les envois. Une adresse du site que l'app ne connaît pas le dit et propose Safari. Les tableaux « Moi », « Boutique et bons » et « Passeport » plus bas donnent l'adresse de chaque écran.

| Fichier | Rôle |
|---|---|
| `ios/App/Shared/CafeGuide.swift` | Logique sans interface : décodage du contrat (`docs/api-mobile.md`), état d'ouverture de la liste, filtres, liens du site |
| `ios/App/App/NativeRoot.swift` | `AppRouter` (qui est à l'écran, natif ou webview), barre basse native, outils de debug |
| `ios/App/App/ExploreView.swift`, `CafeView.swift`, `Design/` | Les deux écrans et les pièces du kit d'interface en SwiftUI |

## Retour arrière

`WCNativeExplorer` dans `ios/App/App/Info.plist` : à `false`, l'app démarre dans la webview seule, comme avant ce lot. Même effet sans recompiler : `xcrun simctl launch <udid> coffee.wheres.app -WCNativeExplorer NO`.

## Logique, sans simulateur

Depuis `mobile/` :

```sh
swiftc -parse-as-library ios/App/Shared/Cafes.swift ios/App/Shared/CafeGuide.swift ios/tests/guide-test.swift -o /tmp/guide && /tmp/guide ios/tests/fixtures/cafe-detail.json
```

Attendu : `guide natif : ok`. Le test couvre l'état d'ouverture (fuseau de Bruxelles été et hiver, après minuit, exceptions, férié non confirmé), la semaine et les jours particuliers, les filtres, les liens du site et les quartiers, les seuils du grain et le décodage (fixture du contrat, réponse abîmée, café mal formé dans la liste, page HTML d'une panne). Le job iOS de `.github/workflows/mobile.yml` le lance (étape « Explorer et fiche natifs, logique »), avec les trois autres tests Swift.

Navigation de la V3 et composition d'Accueil :

```sh
swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Nav,MapContext,Feed}.swift ios/tests/nav-test.swift -o /tmp/nav && /tmp/nav
# la fiche : position de chaque vue, avis d'un membre bloqué, bon valable ici, journal et sa suite, carte
swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche}.swift ios/App/App/Fiche/HeroHeight.swift ios/tests/fiche-test.swift -o /tmp/fiche && /tmp/fiche
```

Attendu : `navigation V3 : ok`. Piles par onglet, onglet retouché, liens dans l'app, parent d'un lien direct, page du site qui bouge seule, retour de connexion, reprise après un arrêt, rangement des cafés, fin de page et grain.

La Carte native :

```sh
swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Nav,MapContext}.swift ios/tests/carte-test.swift -o /tmp/carte && /tmp/carte
swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Nav,MapContext}.swift ios/App/App/Map/PinLean.swift ios/tests/carte-epingle-test.swift -o /tmp/epingle && /tmp/epingle
```

Attendu : `carte native : ok`. Cadrage dans la partie découverte, hauteurs du panneau, liste (chaque café une seule fois, « à confirmer » jamais fermé), « Autour de moi », fond absent ou à moitié en cache, réseau revenu, liens de la carte du site, reprise sans rien qui vienne de la position.

Moi, Amis, Contributions, Woffees, Réglages, À visiter :

```sh
swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Feed,Me}.swift ios/tests/me-test.swift -o /tmp/me && /tmp/me
```

Attendu : `Moi : ok`. Décodage de `/api/me/…` (champs `null`), panne jamais prise pour une déconnexion, réponse récente de la rédaction, phrases des gestes d'ami, tri d'« À visiter », bascule du signet qui finit dans l'état voulu.

La connexion, les réglages, la suppression et les rappels :

```sh
swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Nav,MapContext,Compte,Rappels}.swift ios/tests/compte-test.swift -o /tmp/compte && /tmp/compte
swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche,Nav,MapContext,Passport,Compte,Rappels}.swift ios/App/App/Account/{LoginModel,Reminders}.swift ios/App/App/NearbyPlugin.swift ios/tests/depart-test.swift -o /tmp/depart && /tmp/depart
swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche,Nav,MapContext,Passport,Ecrire}.swift ios/tests/ecrire-test.swift -o /tmp/ecrire && /tmp/ecrire
swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche,Nav,MapContext,Passport,Ecrire,Compte,Rappels}.swift ios/App/App/Write/WriteModel.swift ios/tests/ecrire-modele-test.swift -o /tmp/envois && /tmp/envois
```

`connexion et départ : ok` : les vrais `LoginModel`, `Reminders` et `NearbyPlugin` avec un faux routeur. Un lien reçu n'ouvre rien sans accord et n'exécute aucune intention ; un membre qui part emporte ses notifications, hors ligne aussi ; un interrupteur de rappel se lit et se change sans la page du site, qui recopie à son retour, et la question « Te prévenir… ? » ne se pose qu'une fois.

Attendu : `compte : ok`. Panne jamais prise pour une déconnexion ni pour une suppression, collage du code, adresses de retour limitées au site, connexion récente, dates des rappels, interrupteurs gardés par l’app et question du rappel d’un bon.

Le routeur :

```sh
swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche,Nav,MapContext,Passport,Compte,Rappels}.swift ios/App/App/Shell/Router+Shell.swift ios/tests/routeur-test.swift -o /tmp/routeur && /tmp/routeur
```

Attendu : `routeur : ok`. Le vrai `Router+Shell.swift` avec un faux routeur : un lien touché dans un texte mène à l'onglet, à la fiche ou à la page qu'il nomme, le retour rend le texte, et les cafés visités ne vont qu'au membre qui les a demandés.

Le Passeport natif :

```sh
swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche,Passport}.swift ios/tests/passport-test.swift -o /tmp/passeport && /tmp/passeport
swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche,Nav,MapContext,Passport}.swift ios/App/App/Passport/PassportModel.swift ios/tests/passport-model-test.swift -o /tmp/modele && /tmp/modele
```

Attendu : `passeport natif : ok`, puis `modèle du passeport : ok` (le vrai `PassportModel` avec un faux routeur : relecture hors de son onglet, « vu » renvoyé, demande perdue). Lecture des réponses, quartiers et prochain sticker, demande d'un sticker mérité (réponse perdue, 429, trois essais), révélation une seule fois, journal par mois et par tranche, bilans, dates, cachet identique à celui du site (`src/lib/visit-stamps.ts`).
La refonte artistique (titres, barre, catalogue, livret, planche, partage) :

```sh
swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche,Passport,LivretModel}.swift ios/tests/livret-test.swift -o /tmp/livret && /tmp/livret
swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche,Passport}.swift ios/App/App/Passport/Planche.swift ios/tests/planche-test.swift -o /tmp/planche && /tmp/planche
swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,FeedShape}.swift ios/tests/feedshape-test.swift -o /tmp/feedshape && /tmp/feedshape
swiftc -parse-as-library ios/App/Shared/PosterCut.swift ios/tests/affiche-test.swift -o /tmp/affiche && /tmp/affiche
swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,DesignTokens}.swift ios/tests/dock-test.swift -o /tmp/dock && /tmp/dock
swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche,Passport,StickerExport}.swift ios/tests/partage-test.swift -o /tmp/partage && /tmp/partage
```

Sur un Mac, `mobile/scripts/controle-ios.sh tests` les lance tous.

La Boutique et les bons :

```sh
swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Feed,Me,Shop}.swift ios/tests/shop-test.swift -o /tmp/shop && /tmp/shop
swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche,Nav,MapContext,Feed,Passport,Me,Shop}.swift ios/App/App/Shop/ShopModel.swift ios/tests/shop-model-test.swift -o /tmp/boutique && /tmp/boutique
python3 -B ios/tests/faux_boutique.py
```

Attendu : `Boutique : ok`, `modèle de la Boutique : ok`, puis `fausse boutique : ok`. Le premier : états des offres et des stickers, dernier jour compris, code absent d'un bon utilisé et de toute description, clé d'un échange gardée jusqu'à une réponse sûre, chaque refus de `redeem`, `sticker` et `used`, réponse perdue sans second débit. Le second : le faux site refuse comme `src/domain/shop.ts`, dans le même ordre et avec les mêmes phrases. Une règle change là-bas : la changer ici.

## V3 (App/Shell/, App/Home/, App/Design/)

| Fichier | Rôle |
|---|---|
| `Shared/Nav.swift` | Les règles : onglets, piles, adresses du site, reprise. Pures, testées |
| `App/Shell/ShellView.swift` | Une `NavigationStack` par onglet, gardée en vie ; haut des racines ; photo vers fiche |
| `App/Shell/DockBar.swift`, `Dock.swift` | La barre et le grain |
| `App/Shell/WebStage.swift`, `WebScreen.swift` | La seule webview : cachée, elle porte la session. L'affichage d'une page dans l'app reste dans le code, aucun écran connu ne l'emploie |
| `App/Shell/Router+Shell.swift` | Les gestes, la connexion et la reprise |
| `App/Home/` | Accueil et les listes |
| `App/Map/`, `Shared/MapContext.swift` | La Carte : écran, panneau, MapLibre ; ses calculs, purs et testés |
| `App/Me/`, `Shared/Me.swift` | Moi et ses écrans, À visiter, Aide ; `MeModel` lit et écrit pour tous, en mémoire seulement |
| `App/Passport/`, `Shared/Passport.swift` | Le Passeport : racine, journal, planche, bilans, révélation ; ses règles, pures et testées. `CarnetEntry.swift` : un passage du journal. La trace du jour d'un café se lit par `router.passport.trace(…)` |
| `App/Shop/`, `Shared/Shop.swift` | Boutique, échange, Mes bons, bon à présenter ; `ShopModel` lit et écrit, en mémoire seulement |
| `App/Club/`, `App/Reading/`, `App/Manage/`, `Shared/Club.swift`, `Shared/Manage.swift` | Membres, classement, villes, textes, espace gérant, revendication, Gestion ; `Desk` (`ClubKit.swift`) lit et envoie pour chaque écran, en mémoire seulement |
| `App/Write/`, `Shared/Ecrire.swift` | Écrire : corriger un passage, avis, propositions, visites passées, document, autre ville ; brouillons en mémoire, envoi, photo ; règles pures et testées |
| `App/CafeMember.swift` | Cœur, signet et intention d'un café : une seule source pour toutes ses fiches ouvertes |

Retour arrière : `WCShellV3` à `false` dans `Info.plist`, ou `-WCShellV3 NO` au lancement, rend l'app d'avant (`NativeRoot.swift`).

Étapes du pilote en plus : `tab:Accueil|Carte|Passeport|Boutique`, `follow:<url>` (lien touché dans une page), `moi`, `visiter`, `scroll:filtres`, `scroll:recherche`, `choisir:<slug>` (une ligne de « Où es-tu ? »), `lire:<js>` (écrit dans le journal, avec `-WCPerf YES`, la valeur d'une expression sans point-virgule prise dans la page). `-WCKit YES` ouvre la galerie du kit. `-WCSlow 10` ralentit dix fois la transformation de la barre en grain, pour la regarder ou la filmer (Debug). `-WCWhatsApp YES|NO` montre le détail d'un sticker avec ou sans le bouton « Ajouter un lot » (Debug ; l'envoi n'est jamais simulé, il échoue sans WhatsApp et l'écran le dit). Sur le ticket d'un tampon, une fois la scène finie : `scroll:feuille:souvenir` déplie « Ajouter un souvenir », `scroll:feuille:stickers` touche les stickers gagnés (l'aplat Praline remonte). `-WCWidth 375` et `-WCHeight 647` dessinent l'app à cette taille (647 + la barre d'état : un écran de 375 × 667).

### Moi : les adresses

Un paramètre ou une ancre que l'app ne connaît pas s'ignore.

| Natif | Ce que l'app ne reprend pas |
|---|---|
| Moi (`/fr/profil/`) | |
| Mes amis (`/fr/profil/amis/`) : accepter, refuser, demander, annuler, retirer, bloquer | |
| Mes contributions (`/fr/profil/contributions/`), retrait compris ; proposer (`/fr/contribuer/`) : une feuille | |
| Mon portefeuille (`/fr/passport/portefeuille/`, `#woffees`, `#releve`) : solde, bons à utiliser, relevé | |
| Réglages (`/fr/profil/parametres/`, ancres comprises) : interrupteurs, pseudo et nom, membres bloqués, rappels, export, déconnexion, suppression (`App/Account/`) | |
| Connexion (`/fr/connexion/`, lien reçu par e-mail, après accord) : une feuille par-dessus l'écran affiché | |
| À visiter (`/fr/favorites/`) : retirer, annuler, fiche, Carte | |
| Aide et infos, licences, version | |
| Page d'un membre (`/fr/membres/{pseudo}/`), classement (`?periode=mois`, `?ville=`) | |
| Méthode, horaires, confidentialité, conditions, mentions légales : le texte de `/api/pages/{page}.json`, ancres comprises | |
| Guide d'une ville, sélections, quartier et son tour, ouverts aujourd'hui (`?jour=`) | Une envie inconnue (`tag=`) : la liste s'ouvre sans ce filtre et un message le dit |
| Espace gérant (`/fr/proprietaire/`, `/fr/proprietaire/{café}/`), revendication (`…/revendiquer/`) | |
| Gestion (`/fr/profil/gestion/`, filtres, détail, historique) : admin, vérifié par le site | |

À rejouer après toute retouche : changer un réglage, quitter l'écran, revenir (la ligne a changé) ; se déconnecter (Moi en invité) ; scénario `lent`, passer à `invite` pendant l'attente (rien de l'ancien membre n'apparaît). Pilote : `moi`, `visiter`, `aide`, `montrer:<slug>` (« Voir sur la carte »).

### Club, textes, espace gérant et Gestion

```sh
swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche,Nav,MapContext,Passport,Club,Manage}.swift ios/tests/club-test.swift -o /tmp/club && /tmp/club
```

Attendu : `club, textes, gérant et Gestion : ok`. Le contrat est dans `docs/api-mobile.md`. Un envoi relit toujours l'écran ; sans réponse, l'app dit de vérifier, jamais que c'est fait. Le tour d'un quartier partage sa session avec `coffee-tour.ts` (`wc:app:tour`) : toute retouche de l'un se reporte dans l'autre (`Router+Tour.swift`). Le faux site ne sert pas encore ces lectures.

### Écrire (`App/Write/`)

Avec le faux site, à rejouer après toute retouche : `muet` (réponse perdue : l'app relit, jamais deux envois ; les visites passées repartent avec la même `cle`, que le site ne compte qu'une fois), `refus`, `panne`, `invite` (la connexion s'ouvre, puis la feuille revient avec son brouillon), `gerant` (répondre), `semblable` (café ressemblant), `ferme`, `neuf` (pas encore le droit de donner un avis), `ancien` (site sans ces lectures). Pilote : `avis:<id du café>`, `ecrire:/fr/contribuer/?cafe=<id>`, `ecrire:/fr/contribuer/`, `ecrire:/fr/passport/journal/?passage=01DEMO03`.

### Le compte et la connexion (`App/Account/`)

Une seule session : le cookie HttpOnly de la webview. L'app appelle Better Auth depuis elle, en même origine, puis relit `GET /api/auth/get-session` : ni une connexion, ni une déconnexion, ni une suppression ne s'annoncent sur la seule réponse à l'envoi. Aucun jeton de session ne passe le pont.

Un compte que l'app n'attendait pas (lien reçu, lecture de fond) s'annonce toujours : l'ancien membre est oublié, la feuille « Compte ouvert » dit l'adresse. Un lien parti sans réponse laisse l'heure de la session d'avant dans `wc.lien.avant` (ni jeton ni membre) : la première lecture qui aboutit, même après un arrêt de l'app, la fait vérifier. Le doute tombe quand l'annonce est à l'écran, pas avant.

Chaque écriture dit pour quel membre elle part : `AppRouter.post(…, by:)` pose `x-wc-who` avec le membre du geste (vide pour un invité), et le site refuse (409 `autre_compte`) si ce n'est plus lui. L'app relit alors le compte : plus de session, c'est « session expirée » et les brouillons attendent ; un autre compte s'annonce. Rien n'est renvoyé tout seul. Avec le faux site (`-WCStampBase`), les envois ne passent pas par là : ce trajet s'essaie contre le vrai site lancé en local (`-WCSiteBase`).

`wc.apple.session` garde l'heure de la session ouverte avec Apple, sans jeton ni membre : un accès Apple retiré ne ferme que celle-là. Limite : une session Apple ouverte avant ce repère n'en a pas, et ne se ferme donc pas ; elle finit à son échéance ou à la déconnexion.

Avec le faux site : `invite` (Tamponner ou le signet sur une fiche, se connecter avec un code quelconque, l'action reprend ; `000000` code faux, `111111` périmé, `222222` trop d'essais), `limite` (429 par IP, compte à rebours de 40 s), l'adresse `plein@example.test`, ou toute autre après cinq demandes (429 `TOO_MANY_MAILS` : elle seule attend, en minutes, et son dernier code se tape encore), `vieux` (la suppression demande de se reconnecter), `muet` (réponse perdue : l'état relu décide), `panne` (rien ne change, personne n'est déconnecté) ; pseudo `pris` : refusé ; `apple` (le membre se connecte avec Apple : étapes après la suppression ; pilote `retireapple`, avec `-WCAppleRetire YES`, la session se ferme ; sans, rien ne bouge). Pilote : `connexion`, `compte:identite`, `compte:bloques`, `compte:rappels`, `compte:supprimer`. Apple, Google et le cookie lui-même ne se prouvent que contre le vrai site.

### Boutique et bons : les adresses

| Natif | Autre part dans l'app |
|---|---|
| Boutique (`/fr/boutique/`) : solde, bons, stickers, offres, échange ; un invité se connecte dans la feuille, puis confirme de nouveau | |
| Mes bons (`/fr/passport/portefeuille/#bons`) | |
| Un bon et son code (`#bon-<id>`), « Je l’ai utilisé » pour un code comptoir | Validation d'un code unique par le café : espace gérant |

Le code ne vit que dans `ShopModel.bon`, tant que l'écran du bon est affiché. Aucun journal, cache, préférence ni état repris ne le reçoit ; `scenePhase` le couvre avant la photo du sélecteur d'apps.

À rejouer après toute retouche, contre le faux site seulement : scénarios `epuise`, `depense`, `retiree`, `limite`, `panne`, `casse`, `noir`, `muet`, `avant` (faux_boutique.py), et compter les débits côté serveur ; se déconnecter bon ouvert ; passer en arrière-plan bon ouvert. Pilote : `echange:<id>` (la feuille), `scroll:echange:demander`, `scroll:echange:confirmer`, `scroll:bon:demander`, `scroll:bon:confirmer`, `scroll:boutique:serie|stickers|offres|gagner`. Les écritures du pilote sont refusées sans hôte de test.

### La Carte, à rejouer après toute retouche de `Map/` ou de `Shell/`

« Toi » ne couvre jamais le nombre d’un regroupement (`MeMark`) : `simctl location` à 40 m d’un café, zoomer et dézoomer. Position à 10 m d'un café choisi (`PinLean`) : le dessin de l'épingle s'écarte, un filet le relie au rond, « Toi » se lit dessous ; dézoomer puis zoomer : elle revient sur sa pointe dès qu'il y a de l'air. Au doigt : toucher un regroupement, puis un café, ouvrir sa fiche, revenir, changer d'onglet et revenir : cadrage, choix et hauteur identiques. Panneau déplié, liste lancée, toucher une ligne : la fiche arrive barre ouverte. Retoucher Carte depuis la fiche : retour à la racine.

En Debug : `-WCCam <lat>,<lon>,<zoom>` impose le premier cadrage (comparer au site), `-WCCarteCoupee YES` coupe le réseau du fond et vide son cache, `-WCCarteCoupee cache` le coupe en gardant ce qui a déjà été vu (message après 8 s, cafés toujours là ; un relais HTTPS lancé sur le port 9099 le rétablit, pour essayer « Réessayer »), `-WCPerf YES` écrit la cadence des images de chaque mouvement quand le suivant commence.

```sh
-wc.v3.resume 0 -WCOpen "https://wheres.coffee/fr/carte/?tag=matcha"    # carte native, filtre posé, cafés cadrés
-wc.v3.resume 0 -WCOpen "https://wheres.coffee/fr/carte/?tag=inconnu"  # carte native sans ce filtre, avec un message
```

Le fond et les regroupements se retouchent dans `src/lib/map-style.ts`, les épingles de l'app dans `scripts/map-style.mjs`, puis `node scripts/map-style.mjs`. `tests/unit/map-style.test.ts` échoue si les deux divergent. MapLibre Native est lié au projet Xcode, pas à `CapApp-SPM` que `npx cap sync` réécrit.

### Le Passeport : les adresses

| Adresse | Où elle s'ouvre |
|---|---|
| `/fr/passport/` | Racine native de l'onglet |
| `/fr/passport/journal/` et ses filtres (`statut`, `annee`, `cafe`, `ville`, `vue=cafes`) | Journal natif, filtres repris |
| `/fr/passport/journal/?passage=…` (corriger, retirer, photo) | Feuille native |
| `/fr/passport/document/`, `/fr/passport/remplir/`, tous paramètres et ancres | Natif |
| `/fr/passport/planche/`, un sticker en grand | Natif |
| `/fr/passport/mois/`, `/fr/passport/annee/` | Natif |
| Un paramètre ou une ancre que l'app ne connaît pas | S'ignore : l'écran natif s'ouvre |

Les chiffres, règles et objectifs viennent de l'API (`docs/api-mobile.md`), l'app n'en calcule aucun. Rien du membre n'est écrit sur l'appareil.

`-WCLent 12` joue le tampon et la couverture douze fois plus lentement (Debug) : filmé ainsi, une image toutes les 0,2 s vaut un soixantième de seconde. À rejouer après toute retouche de `Passport/`, avec le faux site (`-WCStampBase`, membre et passages inventés). Scénarios de plus : `neuf`, `attente` (un sticker à demander), `perdu` (attribué, réponse jamais rendue), `limite` (429, `Retry-After: 6`), `indispo` (503) ; `curl -X POST http://127.0.0.1:8765/reset/` remet le sticker à demander. Attendu : un seul sticker montré, une seule fois ; en panne, le dernier passeport lu reste avec son message ; en `invite`, le passeport d'exemple et plus rien du membre. Étapes du pilote : `scroll:planche`, `scroll:quartiers`, `scroll:semaine`, `scroll:suite`, `scroll:page:avant` et `scroll:page:apres` (tourner une page), `scroll:journal:corriger` (le premier passage), `scroll:remplir:cocher` (deux cafés).

### Session expirée et relance, à rejouer après toute retouche du compte ou d'Accueil

- Avec le site local et le proxy (plus bas), une fiche ouverte : supprimer la ligne du membre dans la table `session` de la base locale, toucher le signet, remettre la ligne, revenir à la fiche. Attendu dans le journal du proxy : `POST /api/favorites/` 401 puis un seul 200. Même chose pour le tampon, feuille déjà ouverte : elle se rouvre après la connexion.
- Accueil défilé, puis une fiche (ou un autre onglet) devant, quitter, relancer, revenir : la même rangée en haut. `-wc.v3.resume 0` au lancement ignore l'état gardé.

## Au simulateur

```sh
cd mobile && npm ci && npx cap sync ios
cd ios/App && xcodebuild -project App.xcodeproj -scheme App -configuration Debug -destination 'generic/platform=iOS Simulator' -derivedDataPath /tmp/dd CODE_SIGNING_ALLOWED=NO build
xcrun simctl install <udid> /tmp/dd/Build/Products/Debug-iphonesimulator/App.app
xcrun simctl launch <udid> coffee.wheres.app
```

Arguments de lancement, lus seulement par un build Debug :

| Argument | Effet |
|---|---|
| `-WCAPIBase file:///dossier` | Lit `dossier/api/cafes.json` et `dossier/api/cafes/{ville}/{café}.json` au lieu du site (fixtures, panne simulée avec un dossier absent) |
| `-WCNow 2026-12-28T09:00:00Z` | Fige l'heure des états d'ouverture de la liste |
| `-WCFrom 2026-12-28T22:58:40Z` | Part de cette heure et avance : pour voir passer minuit (un bon qui expire) |
| `-WCOpen <url>` | Ouvre un lien comme le ferait un lien universel |
| `-WCScript "wait:1500;tags:matcha;opennow;query:carré;scroll:kawa-liege;open:<url>;back;tab:Passeport;stamp;explore;js:<code>"` | Enchaîne des étapes sans toucher l'écran. `scroll` prend le slug d'un café (liste) ou `horaires`, `prix`, `liens` (fiche) |
| (suite de `-WCScript`) | `push:matcha`, `push:q=Le Carré` (liste d'une envie ou d'un quartier), `pushcafe:<slug>`, `back` (un écran), `scroll:vue:prix`, `scroll:vue:infos`, `scroll:act:fav` (signet), `scroll:act:like` (cœur), `scroll:demo:actifs` (cœur et signet actifs à l'affichage, sans rien écrire sur le site), `scroll:demo:echec` (le message d'échec), `scroll:act:horaires` (ligne d'ouverture), `scroll:act:photo` (plein écran), `scroll:photo:2`, `scroll:act:bon`, `scroll:vue:journal`, `scroll:avis`, `scroll:habitues`, `scroll:carte-<rang>` (la partie, dans l’ordre du café, à partir de 0), `scroll:cherche:<mot>` (la carte), `scroll:y:600` (défiler), `stamp` (tampon central), `tamponner` (bouton de la fiche), `link:<url>` (lien reçu du système, app ouverte) |
| (suite de `-WCScript`) | `bas` (fin de la liste affichée), `glisser:<nom>` (défile 4 s, note au journal `glisse <nom> images=… retards=… pire=…ms`) |
| `-WCDumpViews YES` | Écrit dans les journaux le nombre de webviews présentes dans la hiérarchie de vues, au lancement et à chaque changement d'écran |
| `-WCPerf YES` | Date la fin de chaque toucher |

Journaux : `xcrun simctl spawn <udid> log stream --predicate 'subsystem == "coffee.wheres.app"'`. Repères : `explore-ready`, `fiche-ready <slug>`, `web-url <chemin>`, `web-loaded <chemin>`, `hier <raison> webviews=<n>`.

Pages HTML du site bloquées : `WC_APP_URL=https://pages-bloquees.invalid/fr/ npx cap sync ios`, recompiler, désinstaller l'app, relancer. Explorer et la fiche doivent s'afficher (`webviews=0`). Remettre ensuite `npx cap sync ios`.

### Avec les vrais cafés : captures de recette

`faux-site.py <port> <variante> --vraies-photos` garde les membres fictifs et les met dans les vrais cafés du guide : liste, fiches, photos et stickers publics de wheres.coffee, lus au lancement (`faux_reel.py`), gardés six heures dans `~/.cache/wheres-recette`, jamais dans le dépôt. Les vrais avis et habitués sont retirés avant d’écrire. Les photos passent par le faux site ; les dessins gardent leur chemin public, que l’app reconnaît, et viennent du site. Sans l’option, rien ne change.

| Variante | Le membre |
|---|---|
| `invite` | Personne |
| `neuf` | Aucun passage, aucun sticker |
| `unseul` | Un sticker de bienvenue, aucun passage |
| `actif` (défaut) | 12 cafés, 13 stickers, un quartier fini, d'autres à un café près |
| `villefinie` | Tous les cafés de Liège, confirmés |
| `pleine` | Tout ce qui se gagne et se vend ; plus aucun objectif |
| `villes` | `actif`, avec Bruxelles et Namur en plus, inventées : la page « Mes villes » du livret |
| `horsligne` | Aucune réponse : la connexion se ferme |

Les autres scénarios (`attente`, `panne`, `muet`…) jouent sur le membre actif. Lancer l'app avec `-WCStampBase` et `-WCAPIBase` sur le même port. Le point focal d'une photo arrive par l'API (`photo.focal`, `docs/api-mobile.md`) ; pour les captures, `/recette/reperes.json` dit ceux du site, `--focaux` les ajoute aux photos pour un essai. Vérifier le mode : `python3 -B mobile/ios/tests/faux_reel.py`.

Sur le Mac, `mobile/ios/tests/recette-ame.sh "<simulateur>"` compile, installe et photographie une liste d'écrans par `-WCScript` (`-h` : les options, `-L` : la liste). Les images montrent des offres, des avis et des habitués inventés sur de vrais cafés : elles servent à la recette, elles ne se publient pas. Une image `<nom>-inachevee.png` n'est pas l'écran demandé : le pilote n'a pas fini en 90 s, l'app est sans doute figée, et la console dit sa dernière étape.

## Tampon natif

« Tamponner » ouvre la feuille native `StampSheet.swift` pour un membre connecté ; les décisions sont dans `Stamp` (`CafeGuide.swift`) et testées par `guide-test.swift`. Retour arrière : `WCNativeStamp` à `false` dans `Info.plist`, ou `-WCNativeStamp NO` au lancement, rend le chemin du site.

Voir l'aller-retour sans rien écrire en production, avec un faux site local (réponses calquées sur `src/pages/api/visits.ts`) :

```sh
python3 mobile/ios/tests/faux-site.py 8765 &          # scénario par défaut : membre
xcrun simctl privacy <udid> grant location coffee.wheres.app
xcrun simctl location <udid> set 50.6413823,5.5700987   # devant The Coffee Liège
xcrun simctl launch <udid> coffee.wheres.app -WCStampBase http://127.0.0.1:8765 \
  -WCOpen https://wheres.coffee/fr/belgique/liege/the-coffee-liege-yosh-club/ \
  -WCScript "wait:9000;tamponner;wait:3000;scroll:feuille:confirmer"

Sans réseau, le tampon dit la même chose que la fiche : `reseau:0;stamp` (message bref, aucune feuille), ou `stamp;wait:2500;reseau:0` (feuille : « Pas de réseau », « Réessayer »). `scroll:feuille:muet` : le service qui ne répond pas, l'action reste. Replié, le grain se range au bout droit de la barre (`replier`, puis `grain` pour la rouvrir).
```

Scénarios (`gerant` : gérant et administrateur ; `echo loin > mobile/ios/tests/scenario`, fichier ignoré par git) : `membre`, `invite`, `loin`, `panne` (503), `muet` (visite enregistrée, réponse jamais rendue), `retour` (les 2 h de « Rebonjour ! » tenues pour écoulées). Le faux site répond aussi à `GET /api/visits/?cafeId=`. Étapes du pilote propres au tampon : `tamponner` (bouton de la fiche), `stamp` (tampon central), `scroll:feuille:confirmer`, `scroll:feuille:noter`, `scroll:feuille:fermer`, `scroll:feuille:hier` (une date passée), `scroll:feuille:passer` (le toucher qui va à la fin), `scroll:feuille:detail`, `scroll:feuille:suite` (le lien de la suite, une fois le ticket posé ; scénarios `quete`, `avis`, `ailleurs` pour ses trois formes). À regarder image par image : le tampon tombe, l'encre n'apparaît qu'à son départ, les stickers un par un, les woffees en dernier ; revenir au Passeport : aucun sticker déjà collé n'y rejoue. `-WCStampBase` n'existe que dans un build Debug.

Membres, classement, ville, textes, espace gérant, revendication et Gestion : `faux_club.py`, refus compris (codes du comptoir et cas en tête du fichier). Scénarios de plus : `attend` (gérant avec un seul avis, sans réponse : tous ses formulaires doivent s'ouvrir), `vieux` (gérant et admin, connexion de plus de 24 h), `concurrent` (la fiche change pendant la correction : 409).

Le faux site ne passe pas par le relais WebView. Pour exercer le vrai `POST /api/visits/` et le vrai relais, sans toucher la production : le site du dépôt lancé en local sur une base jetable, derrière un proxy HTTPS local (`proxy-local.mjs`), et l'app Debug pointée dessus par `-WCSiteBase`.

```sh
git worktree add --detach /tmp/site-local origin/main && cd /tmp/site-local && npm ci
npx tsx scripts/e2e-prepare.ts            # copie neuve seulement : base locale, guide, membres de test déjà connectés (.wrangler/e2e.env)
npx astro dev --port 4419                 # tourne en fond ; `npx astro dev stop` l'arrête
# certificat local, HORS du dépôt : une autorité jetable et un certificat « localhost » (SAN DNS:localhost, serverAuth) dans /tmp/wc-certs
xcrun simctl keychain <udid> add-root-cert /tmp/wc-certs/ca.crt
node mobile/ios/tests/proxy-local.mjs 8443 4419 /tmp/wc-certs /tmp/site-local/.wrangler/e2e.env REVEAL_COOKIE
xcrun simctl launch <udid> coffee.wheres.app -WCSiteBase https://localhost:8443 \
  -WCScript "wait:7000;open:https://localhost:8443/fr/belgique/liege/8grams-store/;wait:4000;tamponner;wait:3000;scroll:feuille:confirmer"
```

Le proxy ajoute la session de test aux requêtes (elle n'entre ni dans l'app ni dans un journal), réécrit `Host` et `Origin`, relaie le rechargement à chaud de Vite. Le fichier `mode` à côté de lui change son comportement : `membre`, `invite` (aucune session), `coupe` (`POST /api/visits/` est traité puis la connexion est coupée : une réponse perdue), `page` (la page garde ses vrais cookies : déconnexion et changement de compte réels ; `follow:https://localhost:8443/__session/REVEAL_COOKIE` pose cette session, à refaire à chaque lancement, et une déconnexion la détruit pour de bon). Le trousseau, donc la collection des widgets, refuse un build de simulateur compilé avec `CODE_SIGNING_ALLOWED=NO` : signer en local (`CODE_SIGN_IDENTITY=-`). `-WCSiteBase` n'est lu que par un build Debug ; une valeur qui n'est pas une adresse `https` sans chemin arrête l'app au lieu de retomber sur la production. Sans `-WCSiteBase` ni `-WCStampBase`, le pilote refuse ses commandes d'écriture (`scroll:feuille:confirmer`, `scroll:feuille:noter`, `scroll:act:fav`, `scroll:act:like`). `relais:<code>` exécute du JavaScript dans le monde du relais (par exemple `relais:Object.defineProperty(navigator,'onLine',{get:()=>false})` pour jouer le hors-ligne). Avec `-WCStampBase`, les bascules du cœur et du signet vont aussi au faux site et `wc:visit` n'est pas émis ; aucune exception ATS n'est ajoutée. Après l'essai : arrêter le serveur et le proxy, supprimer le worktree, effacer le simulateur (`xcrun simctl erase`) pour retirer le certificat.
