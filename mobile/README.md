# App mobile Where's Coffee? (iOS + Android)

## Ce que c'est

**Aujourd'hui** : une coque Capacitor qui charge le site. C'est ce que ce document décrit.

**Cible** (décision du 27/12/2026, issue 219) : Explorer, la fiche café et le retour deviennent natifs, en SwiftUI sur iOS et en Compose sur Android. Le reste de l'app reste chargé depuis le site, et Capacitor reste en place tant que les équivalents manquent. Les écrans natifs lisent le contrat JSON de `docs/api-mobile.md` et les valeurs de design générées depuis `design/tokens.json` (`ios/App/Shared/DesignTokens.swift`, `android/app/src/main/java/coffee/wheres/app/ui/DesignTokens.kt`, à ne pas modifier à la main). `DesignTokens.swift` est dans la cible App du projet Xcode. Un écran natif ne change qu'avec une nouvelle version de l'app.

**iOS, premier lot** : Explorer et la fiche café sont natifs (SwiftUI), le reste est la webview. Fichiers, retour arrière (`WCNativeExplorer`) et vérification : `ios/tests/README.md`.

Une « coque » : une app presque vide qui ouvre https://wheres.coffee/fr/ en plein écran. **Le site est l'app.** La coque n'apporte que ce qu'un site ne peut pas faire seul : l'icône sur l'écran d'accueil, les raccourcis d'icône (Je suis sur place, Passeport, Carte), les vibrations, le partage natif, le rappel du week-end, sur iPhone la notification « Arrête-toi pour un café » et les widgets « Un café près d’ici » et « Mes stickers » (`ios/App/Widget/`) et l'activité en direct du Coffee Tour (`ios/App/App/TourPlugin.swift`), et une page « Pas de réseau » quand il n'y a pas de connexion.

Elle est faite avec Capacitor 9. Rien ne se compile sur ce Mac (ni Xcode ni Android Studio) : c'est GitHub qui fabrique les apps (`.github/workflows/mobile.yml`).

| Dossier | Contenu |
|---|---|
| `capacitor.config.ts` | Les réglages : adresse du site, couleur de fond, splash |
| `www/` | La page hors ligne (la seule page embarquée dans l'app) |
| `assets/` | Les images sources de l'icône et du splash |
| `ios/`, `android/` | Les deux projets natifs |
| `store/` | Les fiches App Store et Google Play |

## Android : Explorer et la fiche en natif (issue 219)

Au lancement, l'app Android montre Explorer en Compose, puis la fiche d'un café, puis le retour. Tout le reste est encore le site, dans la webview.

- **Une seule activité.** `MainActivity.kt` reste l'activité Capacitor (`BridgeActivity`) : webview, plugins, splash et User-Agent ne changent pas. Une couche Compose est posée par-dessus la webview. `AppRouter.kt` montre l'une ou l'autre.
- **La webview cachée part de `/fr/explore/`**, pas de l'accueil, comme sur l'iPhone (`AppRouter.attach`, sans toucher à `capacitor.config.ts`) : le guide de première ouverture du site ne s'y prépare pas. Une préprod (`WC_APP_URL`) garde son adresse.
- **Jamais deux barres.** La barre basse native n'existe qu'avec les écrans natifs. Quand le site est à l'écran, la couche native disparaît et c'est le grain du site qui navigue.
- **Les données** viennent du contrat public (`docs/api-mobile.md`). La logique (ouverture, filtres, liens, formats) est dans `guide/Guide.kt`, sans Android, et se teste en JVM : `./gradlew testDebugUnitTest` (`app/src/test/`, mêmes exemples que `ios/tests/guide-test.swift`).
- **Les liens** reçus (App Links, raccourcis, clics dans le site) passent tous par `SiteLink.parse` : `https`, l'hôte exact, ni port ni identifiants. Une fiche ou Explorer s'ouvrent en natif, le reste va au site.
- **Pictos** : ceux du site, recopiés tracé pour tracé depuis `public/brand/icons/sprite.svg` dans `ui/Icons.kt`. Un picto redessiné se recopie à la main.
- **Cœur et signet « À visiter »** : lus et basculés par un relais en même origine, un `fetch` exécuté dans la webview qui porte la session du site (`AppRouter.call`). Seuls l'identifiant public du café et la réponse passent par le pont ; aucun cookie n'est lu. Sans session, le signet mène à la connexion du site puis revient à la fiche.
- **La pile native** : fiches et listes filtrées (quartier, attribut) se dépilent pas à pas ; chaque écran garde son onglet et sa position (`NativeRoot`, `rememberSaveableStateHolder`).
- **Aucune bibliothèque tierce.** Compose et AndroidX seulement. Le chargeur d'images est maison (`guide/Store.kt`).

**Retour arrière** : passer `wc_native_explorer` à `false` dans `android/app/src/main/res/values/wc_native.xml`, puis republier. L'app démarre alors comme avant, dans la webview seule. Pour l'essayer sans recompiler, sur un build debug : `adb shell am start -n coffee.wheres.app/.MainActivity --ez wc_native_explorer false` (un build publié ignore cet extra).

**Limites connues** : la distance ne s'affiche que si le téléphone a une position récente déjà accordée ; les liens du site vers Explorer ou une fiche ne redeviennent natifs que si le WebView du téléphone sait injecter un script au début du document (Chrome 88 ou plus récent, sinon ils restent des pages du site).

## Quand faut-il republier sur les stores ?

**Non**, pour tout ce qui est sur le site : nouvelle page, nouveau café, texte, couleur, nouvelle fonctionnalité du passeport. Dès que le site est déployé, l'app l'affiche.

**Oui**, seulement quand quelque chose change dans ce dossier `mobile/` :

- l'icône ou le splash (`assets/`, puis `npm run assets`) ;
- l'intro de l'iPhone (`ios/App/App/LaunchIntro.swift`, dessins : `node scripts/app-intro-png.mjs`), qui reprend celle du site : les deux changent ensemble ;
- la page hors ligne (`www/`) ;
- une permission (caméra, position, notifications) ou un raccourci d'icône ;
- un nouveau plugin natif, ou une montée de version de Capacitor ;
- les réglages de `capacitor.config.ts`.

## Fabriquer l'app

Le workflow **App mobile** part tout seul à chaque push qui touche `mobile/` (sauf `store/` et les `.md`). Pour le lancer à la main : GitHub, onglet **Actions**, **App mobile**, **Run workflow**, choisir la branche. Ce bouton n'apparaît qu'une fois le workflow présent sur la branche principale.

Il fait deux choses :

- **Android** : un APK de test, toujours. Un fichier AAB signé pour Google Play si les secrets Android existent.
- **iOS** : une compilation de vérification pour le simulateur, toujours. Une fusion n'envoie rien : l'envoi vers TestFlight part d'un Mac (`scripts/testflight.sh`), GitHub ne trouvant pas toujours de Mac libre. En secours, un lancement à la main depuis `main` avec la case « testflight » fait la même chose, après l'accord de Quentin (**Actions**, le lancement, **Review deployments**).

Le job iOS coûte dix fois plus de minutes que le job Android : inutile de le relancer sans raison.

En le lançant à la main, la case **fumee** fait tourner l'app dans un émulateur Android et un simulateur iPhone. Sur Android, `scripts/fumee-android.mjs` parcourt Explorer et la fiche natifs, le retour, un App Link, la mort du processus, puis une page du site où il vérifie le mode app et le pont natif, et enfin l'ancien démarrage. Les captures et les temps mesurés sont dans les artefacts `fumee-android` et `fumee-ios`.

### Récupérer l'APK et l'essayer

1. Ouvre le run terminé (onglet Actions), descends jusqu'à **Artifacts**.
2. Télécharge `wheres-coffee-debug-apk` et dézippe : tu obtiens `app-debug.apk`.
3. Envoie ce fichier sur un téléphone Android et ouvre-le (Android demande d'autoriser l'installation depuis cette source).

L'AAB signé (`wheres-coffee-release-aab`) se dépose dans la Play Console. Le build iOS, lui, arrive dans TestFlight par `scripts/testflight.sh`.

## Secrets GitHub à créer

Dans le dépôt : **Settings**, **Secrets and variables**, **Actions**, **New repository secret**. Sans eux, le workflow fonctionne quand même, il ne fait que les builds de test.

### Android (compte Google Play Console, 25 $ une fois)

| Secret | D'où il vient |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | Le fichier de clé d'envoi (keystore), encodé en base64. Voir ci-dessous. |
| `ANDROID_KEYSTORE_PASSWORD` | Le mot de passe choisi à la création du keystore |
| `ANDROID_KEY_ALIAS` | Le nom de la clé dans le keystore (`upload` ci-dessous) |
| `ANDROID_KEY_PASSWORD` | Le mot de passe de la clé (le même que celui du keystore avec la commande ci-dessous) |

Créer le keystore, une seule fois, sans rien installer (remplace `MOT_DE_PASSE`) :

```sh
openssl req -x509 -newkey rsa:2048 -nodes -days 10000 -subj "/CN=Where's Coffee" -keyout cle.pem -out cert.pem
openssl pkcs12 -export -in cert.pem -inkey cle.pem -name upload -passout pass:MOT_DE_PASSE -out upload.keystore
base64 -i upload.keystore | pbcopy   # le secret ANDROID_KEYSTORE_BASE64 est dans le presse-papiers
rm cle.pem cert.pem
```

Garde `upload.keystore` et son mot de passe en lieu sûr, **hors du dépôt** : sans eux, plus de mise à jour possible sans passer par le support Google. Cette recette n'a pas encore servi : à valider au premier AAB signé.

### iOS (Apple Developer Program, 99 $ par an)

| Secret | D'où il vient |
|---|---|
| `APPLE_TEAM_ID` | developer.apple.com, **Membership details**, « Team ID » (10 caractères) |
| `ASC_KEY_ID` | App Store Connect, **Users and Access**, **Integrations**, **App Store Connect API** : crée une clé d'équipe avec le rôle **Admin**. « Key ID » de cette clé. |
| `ASC_ISSUER_ID` | Même page, « Issuer ID » en haut |
| `ASC_KEY_P8` | Le fichier `.p8` de cette clé (téléchargeable une seule fois) : colle tout son contenu, lignes `BEGIN` et `END` comprises |

Ces quatre valeurs vont dans l'espace protégé, pas dans les secrets du dépôt : **Settings**, **Environments**, **testflight**, **Add environment secret**, sous les noms `TESTFLIGHT_APPLE_TEAM_ID`, `TESTFLIGHT_ASC_KEY_ID`, `TESTFLIGHT_ASC_ISSUER_ID` et `TESTFLIGHT_ASC_KEY_P8`. Un envoi ne les lit que depuis `main` et après l'accord de Quentin. Les anciens secrets du dépôt restent en secours jusqu'au premier envoi réussi avec ceux-ci ; l'étape « Origine des clés » dit lesquels ont servi.

Avant le premier envoi, crée la fiche de l'app dans App Store Connect avec l'identifiant `coffee.wheres.app`.

## Ouvrir un lien wheres.coffee dans l'app

Pour qu'un lien `https://wheres.coffee/...` ouvre l'app plutôt que le navigateur, le site doit publier deux fichiers de preuve. Ils sont servis par le site dès que ces deux variables existent côté Cloudflare : `APPLE_TEAM_ID` (le même que ci-dessus) et `ANDROID_CERT_SHA256` (Play Console, **Intégrité de l'app**, empreinte SHA-256 de la clé de signature d'application).
