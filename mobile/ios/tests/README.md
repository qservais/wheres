# Explorer et fiche café natifs (iOS) : vérifier

Premier lot natif de l'issue 219. Écrans natifs : Explorer et la fiche café. Tout le reste (Carte, Tampon, Passeport, Moi, connexion, boutique…) reste la webview du site.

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
swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche}.swift ios/tests/fiche-test.swift -o /tmp/fiche && /tmp/fiche
```

Attendu : `navigation V3 : ok`. Piles par onglet, onglet retouché, liens dans l'app, parent d'un lien direct, page du site qui bouge seule, retour de connexion, reprise après un arrêt, rangement des cafés, fin de page et grain.

La Carte native :

```sh
swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Nav,MapContext}.swift ios/tests/carte-test.swift -o /tmp/carte && /tmp/carte
```

Attendu : `carte native : ok`. Cadrage dans la partie découverte, hauteurs du panneau, liste (chaque café une seule fois, « à confirmer » jamais fermé), « Autour de moi », fond absent ou à moitié en cache, réseau revenu, liens de la carte du site, reprise sans rien qui vienne de la position.

## V3 (App/Shell/, App/Home/, App/Design/)

| Fichier | Rôle |
|---|---|
| `Shared/Nav.swift` | Les règles : onglets, piles, adresses du site, reprise. Pures, testées |
| `App/Shell/ShellView.swift` | Une `NavigationStack` par onglet, gardée en vie ; haut des racines ; photo vers fiche |
| `App/Shell/DockBar.swift`, `Dock.swift` | La barre et le grain |
| `App/Shell/WebStage.swift`, `WebScreen.swift` | La seule webview, montrée dans l'écran web affiché ; image fixe des autres ; pages à relire après une action native |
| `App/Shell/Router+Shell.swift` | Les gestes, la connexion et la reprise |
| `App/Home/` | Accueil et les listes |
| `App/Map/`, `Shared/MapContext.swift` | La Carte : écran, panneau, MapLibre ; ses calculs, purs et testés |
| `App/CafeMember.swift` | Cœur, signet et intention d'un café : une seule source pour toutes ses fiches ouvertes |

Retour arrière : `WCShellV3` à `false` dans `Info.plist`, ou `-WCShellV3 NO` au lancement, rend l'app d'avant (`NativeRoot.swift`).

Étapes du pilote en plus : `tab:Accueil|Carte|Passeport|Boutique`, `follow:<url>` (lien touché dans une page), `moi`, `visiter`, `scroll:filtres`, `scroll:recherche`, `choisir:<slug>` (une ligne de « Où es-tu ? »), `lire:<js>` (écrit dans le journal, avec `-WCPerf YES`, la valeur d'une expression sans point-virgule prise dans la page). `-WCKit YES` ouvre la galerie du kit. `-WCWidth 375` et `-WCHeight 647` dessinent l'app à cette taille (647 + la barre d'état : un écran de 375 × 667).

### La Carte, à rejouer après toute retouche de `Map/` ou de `Shell/`

Au doigt : toucher un regroupement, puis un café, ouvrir sa fiche, revenir, changer d'onglet et revenir : cadrage, choix et hauteur identiques. Panneau déplié, liste lancée, toucher une ligne : la fiche arrive barre ouverte. Retoucher Carte depuis la fiche : retour à la racine.

En Debug : `-WCCam <lat>,<lon>,<zoom>` impose le premier cadrage (comparer au site), `-WCCarteCoupee YES` coupe le réseau du fond et vide son cache, `-WCCarteCoupee cache` le coupe en gardant ce qui a déjà été vu (message après 8 s, cafés toujours là ; un relais HTTPS lancé sur le port 9099 le rétablit, pour essayer « Réessayer »), `-WCPerf YES` écrit la cadence des images de chaque mouvement quand le suivant commence.

```sh
-wc.v3.resume 0 -WCOpen "https://wheres.coffee/fr/carte/?tag=matcha"    # carte native, filtre posé, cafés cadrés
-wc.v3.resume 0 -WCOpen "https://wheres.coffee/fr/carte/?nonvisites=1"  # page du site, par-dessus la carte native
```

Le style ne se retouche que dans `src/lib/map-style.ts`, puis `node scripts/map-style.mjs`. `tests/unit/map-style.test.ts` échoue si les deux divergent. MapLibre Native est lié au projet Xcode, pas à `CapApp-SPM` que `npx cap sync` réécrit.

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
| `-WCOpen <url>` | Ouvre un lien comme le ferait un lien universel |
| `-WCScript "wait:1500;tags:matcha;opennow;query:carré;scroll:kawa-liege;open:<url>;back;tab:Passeport;stamp;explore;js:<code>"` | Enchaîne des étapes sans toucher l'écran. `scroll` prend le slug d'un café (liste) ou `horaires`, `prix`, `liens` (fiche) |
| (suite de `-WCScript`) | `push:matcha`, `push:q=Le Carré` (liste d'une envie ou d'un quartier), `pushcafe:<slug>`, `back` (un écran), `scroll:vue:prix`, `scroll:vue:infos`, `scroll:act:fav` (signet), `scroll:act:like` (cœur), `scroll:demo:actifs` (cœur et signet actifs à l'affichage, sans rien écrire sur le site), `scroll:demo:echec` (le message d'échec), `scroll:act:horaires` (ligne d'ouverture), `scroll:act:photo` (plein écran), `scroll:photo:2`, `scroll:act:bon`, `scroll:vue:journal`, `scroll:avis`, `scroll:habitues`, `scroll:carte-<rang>` (la partie, dans l’ordre du café, à partir de 0), `scroll:cherche:<mot>` (la carte), `scroll:y:600` (défiler), `stamp` (tampon central), `tamponner` (bouton de la fiche), `link:<url>` (lien reçu du système, app ouverte) |
| `-WCDumpViews YES` | Écrit dans les journaux le nombre de webviews présentes dans la hiérarchie de vues, au lancement et à chaque changement d'écran |
| `-WCOldBars YES` | Force le rendu des boutons du haut d'avant iOS 26 (ronds Crema, voile sur la photo) |
| `-WCPerf YES` | Date la fin de chaque toucher |

Journaux : `xcrun simctl spawn <udid> log stream --predicate 'subsystem == "coffee.wheres.app"'`. Repères : `explore-ready`, `fiche-ready <slug>`, `web-url <chemin>`, `web-loaded <chemin>`, `hier <raison> webviews=<n>`.

Pages HTML du site bloquées : `WC_APP_URL=https://pages-bloquees.invalid/fr/ npx cap sync ios`, recompiler, désinstaller l'app, relancer. Explorer et la fiche doivent s'afficher (`webviews=0`). Remettre ensuite `npx cap sync ios`.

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
```

Scénarios (`echo loin > mobile/ios/tests/scenario`, fichier ignoré par git) : `membre`, `invite`, `loin`, `panne` (503), `muet` (visite enregistrée, réponse jamais rendue), `retour` (les 2 h de « Rebonjour ! » tenues pour écoulées). Le faux site répond aussi à `GET /api/visits/?cafeId=`. Étapes du pilote propres au tampon : `tamponner` (bouton de la fiche), `stamp` (tampon central), `scroll:feuille:confirmer`, `scroll:feuille:noter`, `scroll:feuille:fermer`. `-WCStampBase` n'existe que dans un build Debug.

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

Le proxy ajoute la session de test aux requêtes (elle n'entre ni dans l'app ni dans un journal), réécrit `Host` et `Origin`, relaie le rechargement à chaud de Vite. Le fichier `mode` à côté de lui change son comportement : `membre`, `invite` (aucune session), `coupe` (`POST /api/visits/` est traité puis la connexion est coupée : une réponse perdue). `-WCSiteBase` n'est lu que par un build Debug ; une valeur qui n'est pas une adresse `https` sans chemin arrête l'app au lieu de retomber sur la production. Sans `-WCSiteBase` ni `-WCStampBase`, le pilote refuse ses commandes d'écriture (`scroll:feuille:confirmer`, `scroll:feuille:noter`, `scroll:act:fav`, `scroll:act:like`). `relais:<code>` exécute du JavaScript dans le monde du relais (par exemple `relais:Object.defineProperty(navigator,'onLine',{get:()=>false})` pour jouer le hors-ligne). Avec `-WCStampBase`, les bascules du cœur et du signet vont aussi au faux site et `wc:visit` n'est pas émis ; aucune exception ATS n'est ajoutée. Après l'essai : arrêter le serveur et le proxy, supprimer le worktree, effacer le simulateur (`xcrun simctl erase`) pour retirer le certificat.
