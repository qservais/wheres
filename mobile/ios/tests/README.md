# Explorer et fiche café natifs (iOS) : vérifier

Premier lot natif de l'issue 219. Écrans natifs : Explorer et la fiche café. Tout le reste (Carte, Tampon, Passeport, Moi, connexion, boutique…) reste la webview du site.

| Fichier | Rôle |
|---|---|
| `ios/App/Shared/CafeGuide.swift` | Logique sans interface : décodage du contrat (`docs/api-mobile.md`), état d'ouverture de la liste, filtres, liens du site |
| `ios/App/App/NativeRoot.swift` | `AppRouter` (qui est à l'écran, natif ou webview), barre basse native, outils de debug |
| `ios/App/App/ExploreView.swift`, `CafeView.swift`, `NativeKit.swift` | Les deux écrans et les pièces du kit d'interface en SwiftUI |

## Retour arrière

`WCNativeExplorer` dans `ios/App/App/Info.plist` : à `false`, l'app démarre dans la webview seule, comme avant ce lot. Même effet sans recompiler : `xcrun simctl launch <udid> coffee.wheres.app -WCNativeExplorer NO`.

## Logique, sans simulateur

Depuis `mobile/` :

```sh
swiftc -parse-as-library ios/App/Shared/Cafes.swift ios/App/Shared/CafeGuide.swift ios/tests/guide-test.swift -o /tmp/guide && /tmp/guide ios/tests/fixtures/cafe-detail.json
```

Attendu : `guide natif : ok`. Le test couvre l'état d'ouverture (fuseau de Bruxelles été et hiver, après minuit, exceptions, férié non confirmé), la semaine et les jours particuliers, les filtres, les liens du site et les quartiers, les seuils du grain et le décodage (fixture du contrat, réponse abîmée, café mal formé dans la liste, page HTML d'une panne). Le job iOS de `.github/workflows/mobile.yml` le lance (étape « Explorer et fiche natifs, logique »), avec les trois autres tests Swift.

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
| (suite de `-WCScript`) | `push:matcha`, `push:q=Le Carré` (liste d'une envie ou d'un quartier), `pushcafe:<slug>`, `back` (un écran), `scroll:vue:prix`, `scroll:vue:infos`, `scroll:act:fav` (signet), `scroll:demo:actifs` (cœur et signet actifs à l'affichage, sans rien écrire sur le site), `scroll:demo:echec` (le message d'échec), `scroll:act:horaires` (ligne d'ouverture), `stamp` (tampon central), `tamponner` (bouton de la fiche), `link:<url>` (lien reçu du système, app ouverte) |
| `-WCDumpViews YES` | Écrit dans les journaux le nombre de webviews présentes dans la hiérarchie de vues, au lancement et à chaque changement d'écran |
| `-WCOldBars YES` | Force le rendu des boutons du haut d'avant iOS 26 (ronds Crema, voile sur la photo) |
| `-WCPerf YES` | Date la fin de chaque toucher |

Journaux : `xcrun simctl spawn <udid> log stream --predicate 'subsystem == "coffee.wheres.app"'`. Repères : `explore-ready`, `fiche-ready <slug>`, `web-url <chemin>`, `web-loaded <chemin>`, `hier <raison> webviews=<n>`.

Pages HTML du site bloquées : `WC_APP_URL=https://pages-bloquees.invalid/fr/ npx cap sync ios`, recompiler, désinstaller l'app, relancer. Explorer et la fiche doivent s'afficher (`webviews=0`). Remettre ensuite `npx cap sync ios`.
