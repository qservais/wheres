#!/bin/bash
# Contrôle de l'app iPhone sur un Mac : tests Swift sans simulateur, puis build simulateur. Remplace la tâche iOS de GitHub.
#   controle-ios.sh [tests|build|tout] [dossier de travail]   (après `npm ci` et `npx cap sync ios` dans mobile/)
# Un test à la fois : 8 Go de mémoire ne tiennent pas plus.
set -uo pipefail
cd "$(dirname "$0")/.."
MODE=${1:-tout} TMP=${2:-$HOME/Library/Caches/wc-ame}
mkdir -p "$TMP/tests"; T="$TMP/tests"; KO=0
# Enchaîner par && : avec un point-virgule, un échec au milieu passerait pour un succès.
essai() { if bash -c "set -e; T='$T'; $2" > "$T/journal.txt" 2>&1; then echo "ok      $1"; else KO=1; echo "ÉCHEC   $1"; grep -E 'error:|Fatal|échec' "$T/journal.txt" | head -12; tail -4 "$T/journal.txt"; fi; }
if [ "$MODE" != build ]; then
essai "Choix des cafés surveillés" 'swiftc -parse-as-library ios/App/Shared/Cafes.swift scripts/proximite-test.swift -o "$T/proximite" && "$T/proximite"'
essai "Messages des widgets" 'swiftc -parse-as-library ios/App/Shared/{Cafes,StickerBook}.swift ios/App/Widget/NearbyEntry.swift scripts/widgets-test.swift -o "$T/widgets" && "$T/widgets"'
essai "Coffee Tour, prochain café et progression" 'swiftc -parse-as-library ios/App/Shared/Cafes.swift ios/App/Shared/CoffeeTour.swift scripts/tour-test.swift -o "$T/tour" && "$T/tour"'
essai "Explorer et fiche natifs, logique" 'swiftc -parse-as-library ios/App/Shared/Cafes.swift ios/App/Shared/CafeGuide.swift ios/tests/guide-test.swift -o "$T/guide" && "$T/guide" ios/tests/fixtures/cafe-detail.json'
essai "Navigation V3 et Accueil, logique" 'swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Nav,MapContext,Feed}.swift ios/tests/nav-test.swift -o "$T/nav" && "$T/nav"'
essai "Carte native, logique" 'swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Nav,MapContext}.swift ios/tests/carte-test.swift -o "$T/carte" && "$T/carte"'
essai "Carte, épingle du café choisi et « Toi »" 'swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Nav,MapContext}.swift ios/App/App/Map/PinLean.swift ios/tests/carte-epingle-test.swift -o "$T/epingle" && "$T/epingle"'
essai "Fiche, logique (positions, avis, bon, journal, carte)" 'swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche}.swift ios/App/App/Fiche/HeroHeight.swift ios/tests/fiche-test.swift -o "$T/fiche" && "$T/fiche"'
essai "Moi et À visiter, logique" 'swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Feed,Me}.swift ios/tests/me-test.swift -o "$T/me" && "$T/me"'
essai "Compte natif, logique (connexion, réglages, suppression, rappels)" 'swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Nav,MapContext,Compte,Rappels}.swift ios/tests/compte-test.swift -o "$T/compte" && "$T/compte"'
essai "Compte natif, connexion et départ d'un membre avec un faux routeur" 'swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche,Nav,MapContext,Passport,Compte,Rappels}.swift ios/App/App/Account/{LoginModel,Reminders}.swift ios/App/App/NearbyPlugin.swift ios/tests/depart-test.swift -o "$T/depart" && "$T/depart"'
essai "Passeport natif, logique" 'swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche,Passport}.swift ios/tests/passport-test.swift -o "$T/passeport" && "$T/passeport"'
essai "Passeport natif, modèle avec un faux routeur" 'swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche,Nav,MapContext,Passport}.swift ios/App/App/Passport/PassportModel.swift ios/tests/passport-model-test.swift -o "$T/modele" && "$T/modele"'
essai "Boutique et bons, logique (refus du site, réponse perdue, code)" 'swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Feed,Me,Shop}.swift ios/tests/shop-test.swift -o "$T/shop" && "$T/shop" && swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche,Nav,MapContext,Feed,Passport,Me,Shop}.swift ios/App/App/Shop/ShopModel.swift ios/tests/shop-model-test.swift -o "$T/boutique" && "$T/boutique" && python3 -B ios/tests/faux_boutique.py'
essai "Club, textes, espace gérant et Gestion, logique" 'swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche,Nav,MapContext,Passport,Club,Manage}.swift ios/tests/club-test.swift -o "$T/club" && "$T/club"'
essai "Écrire, logique (passage, avis, visites passées, proposition, photo)" 'swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche,Nav,MapContext,Passport,Ecrire}.swift ios/tests/ecrire-test.swift -o "$T/ecrire" && "$T/ecrire"'
essai "Écrire, envois avec un faux routeur" 'swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche,Nav,MapContext,Passport,Ecrire,Compte,Rappels}.swift ios/App/App/Write/WriteModel.swift ios/tests/ecrire-modele-test.swift -o "$T/envois" && "$T/envois"'
essai "Routeur, liens d'un écran natif et retour" 'swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche,Nav,MapContext,Passport,Compte,Rappels}.swift ios/App/App/Shell/Router+Shell.swift ios/tests/routeur-test.swift -o "$T/routeur" && "$T/routeur"'
essai "Titres d'affiche, coupe et accents" 'swiftc -parse-as-library ios/App/Shared/PosterCut.swift ios/tests/affiche-test.swift -o "$T/affiche" && "$T/affiche"'
essai "Partage des stickers, logique" 'swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche,Passport,StickerExport}.swift ios/tests/partage-test.swift -o "$T/partage" && "$T/partage"'
essai "Livret du Passeport" 'swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche,Passport,LivretModel}.swift ios/tests/livret-test.swift -o "$T/livret" && "$T/livret"'
essai "Planche de stickers" 'swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Fiche,Passport}.swift ios/App/App/Passport/Planche.swift ios/tests/planche-test.swift -o "$T/planche" && "$T/planche"'
essai "Mise en page du catalogue" 'swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,FeedShape}.swift ios/tests/feedshape-test.swift -o "$T/feedshape" && "$T/feedshape"'
essai "Accueil : contrat, ville, à deux pas, tris" 'swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Accueil}.swift ios/tests/accueil-test.swift -o "$T/accueil" && "$T/accueil"'
essai "Accueil, changement de ville et réponses tardives avec un faux site" 'swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Nav,MapContext,Accueil,Passport,Fiche}.swift ios/App/App/Home/AccueilModel.swift ios/tests/ville-test.swift -o "$T/ville" && "$T/ville"'
essai "Barre et grain" 'swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,DesignTokens}.swift ios/tests/dock-test.swift -o "$T/dock" && "$T/dock"'
essai "Introduction et gestes du grain, mêmes places que le site" 'swiftc -parse-as-library ios/App/App/{IntroScore,Ame/GrainBook}.swift ios/tests/intro-test.swift -o "$T/intro" && "$T/intro" ../public/motion/intro/poses.json ios/tests/fixtures/intro-places.json ../design/grain ../public/motion/grain'
fi
if [ "$MODE" != tests ]; then
  L="$TMP/build.log"
  nice -n 5 xcodebuild -project ios/App/App.xcodeproj -scheme App -configuration Debug -destination 'generic/platform=iOS Simulator' \
    ARCHS=arm64 ONLY_ACTIVE_ARCH=NO -derivedDataPath "$TMP/dd" CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO build > "$L" 2>&1 || KO=1
  grep -E 'error:|BUILD' "$L" | sort -u | head -40
  for x in CafeWidget CafeStickers; do test -d "$TMP/dd/Build/Products/Debug-iphonesimulator/App.app/PlugIns/$x.appex" || { KO=1; echo "ÉCHEC   extension $x absente"; }; done
fi
exit $KO
