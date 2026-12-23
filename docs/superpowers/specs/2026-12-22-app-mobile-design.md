# App mobile Where's Coffee? (iOS + Android) — design

Date : 22/12/2026. But : publier l'app sur l'App Store et Google Play, avec toute la gamification, et que toute nouveauté web arrive dans l'app sans travail en double.

## Décision d'architecture

**Coque Capacitor 9 qui charge `https://wheres.coffee` (server.url).** Le site EST l'app : passeport, tampons, stickers, woffees, classement, boutique, scanner, carte. Une nouveauté web est dans l'app dès son déploiement, sans release store.

Rejeté : réécriture React Native / SwiftUI + Kotlin (chaque fonctionnalité à refaire 2 ou 3 fois, contraire au but).

Une release store n'est nécessaire que pour : nouveau plugin natif, icône/splash, permissions, version de Capacitor.

Identifiants : bundle / applicationId `coffee.wheres.app`, nom « Where's Coffee? », dossier `mobile/`.

## Règle de parité (à respecter pour toujours)

1. On développe pour le web, en mobile d'abord. Rien n'est codé « pour l'app » côté serveur.
2. Le mode app est **uniquement client** : `<html data-app="ios|android">`, posé par un script inline du `<head>` à partir du suffixe d'User-Agent `WheresCoffeeApp/<version> (ios|android)`. Les pages publiques sont en cache périphérique (`s-maxage=300`) : **aucune page en cache ne varie selon l'User-Agent côté serveur**. Seules les pages `private, no-store` (connexion…) peuvent lire l'UA côté serveur.
3. Le natif est un enrichissement progressif : `src/scripts/native.ts` appelle `window.Capacitor.Plugins.*` s'il existe et ne fait rien sinon. Aucune dépendance npm Capacitor dans le build web.
4. Le projet Playwright `app` (UA de l'app) repasse les parcours principaux : toute nouvelle page est vérifiée en mode app.

## Mode app (web)

- `html[data-app]` : pied de page web masqué, en-tête allégé (logo, scanner, solde restent), zones sûres (encoche, barre d'accueil), pas de surbrillance au toucher ni de sélection de texte sur le chrome, pas de rebond horizontal. La barre flottante (TabBar) reste la navigation : c'est déjà le design de l'app. Charte inchangée (tokens.css, riso, Bowlby One).
- `src/scripts/native.ts`, chargé par Base, actif seulement si `data-app` :
  - haptique : check-in confirmé, révélation de sticker / secret, like, changement d'onglet ;
  - bouton retour Android : `history.back()` sinon quitter l'app ;
  - partage : `navigator.share`, repli sur le plugin Share ;
  - liens profonds : `appUrlOpen` d'origine wheres.coffee → navigation dans la webview ;
  - barre d'état aux couleurs Crema / Cobalt, splash masqué quand la page est prête ;
  - rappel du week-end (optionnel, désactivé par défaut) : notification locale hebdomadaire, interrupteur dans Moi → Paramètres, visible seulement dans l'app. Texte : aucune règle de sticker secret révélée.

## Connexion dans l'app

Google refuse OAuth dans les webviews et le lien magique s'ouvre dans le navigateur : dans l'app, la connexion se fait par **code à 6 chiffres reçu par e-mail** (plugin `emailOTP` de Better Auth, table `verification` existante, aucune migration). Le bouton Google est masqué dans l'app (donc pas d'obligation « Sign in with Apple »). Sur le web, rien ne change.

Suppression de compte : déjà dans Moi → Paramètres (exigence Apple 5.1.1).

## Coque native (`mobile/`)

- `capacitor.config.ts` : `server.url` = prod, `allowNavigation` limité à wheres.coffee, `appendUserAgent`, `server.errorPath` = page hors ligne locale (mascotte, bouton Réessayer).
- Plugins : app, haptics, share, splash-screen, status-bar, local-notifications. Rien d'autre.
- iOS (SPM, pas de CocoaPods) : libellés de permission caméra / position / photos en français, glisser pour revenir (l'écran seul, voir `docs/v2.1-navigation.md`), raccourcis d'icône (Scanner, Passeport, Carte).
- Android : permissions caméra / position, raccourcis d'icône identiques, bouton retour.
- Icônes et splash générés depuis le kit (`public/brand/logos/app-icon.svg`, fond Crema `#F5EDDA`).
- Liens universels : `/.well-known/apple-app-site-association` et `assetlinks.json` servis par `src/worker.ts`, seulement si `APPLE_TEAM_ID` / `ANDROID_CERT_SHA256` sont définis.

## CI (`.github/workflows/mobile.yml`)

Pas de Xcode ni d'Android Studio en local : tout se construit sur GitHub Actions, déclenché à la main ou sur modification de `mobile/**`.
- Android : APK debug (vérification) ; AAB signé si les secrets de signature existent.
- iOS : build simulateur (vérification) ; archive + TestFlight si les secrets App Store Connect existent.

## Kit stores (`mobile/store/`)

Fiches FR (principale) + EN : nom, sous-titre, description, mots-clés, notes pour la revue Apple (compte de test, explication des fonctions natives), réponses « confidentialité des données » des deux stores, classification d'âge, captures générées par Playwright en mode app aux tailles exigées.

## Hors périmètre v1 (proposé ensuite)

- Notifications push (nouveau café, sticker débloqué) : demande une clé APNs et un projet Firebase.
- Sticker exclusif à l'app : demande un dessin du kit, on n'invente pas d'illustration.
- Widget d'écran d'accueil (progression du passeport).
- Scanner natif (le scanner web fonctionne dans la webview).

## Risque connu

Apple 4.2 (« site web emballé ») : atténué par haptique, raccourcis d'icône, notification locale, page hors ligne, caméra et position. Non garanti ; les push et le widget sont les renforts prévus si la revue coince.
