#!/bin/bash
# Recette des surfaces hors de l'app, à lancer sur le Mac : widgets, écran verrouillé, Coffee Tour et iMessage sur un simulateur iOS 26 ou plus récent.
# Deux sortes de scènes : « app » montre les vues seules dans l'app (App/Ame/SurfacesGalerie.swift, tous les états), « test » pilote le vrai écran d'accueil
# (surfaces/SurfacesTests.swift, un projet Xcode engendré hors du dépôt).
#
#   mobile/ios/tests/recette-surfaces.sh "iPhone 18 Pro"                 # nom ou identifiant ; toutes les scènes
#   mobile/ios/tests/recette-surfaces.sh <udid> accueil ilot             # seulement celles dont le nom commence ainsi
#   mobile/ios/tests/recette-surfaces.sh -n -o /tmp/s <udid> appli -- -UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL
#
#   -o <dossier>   où vont les images (défaut : un dossier daté sous $TMPDIR, jamais dans le dépôt)
#   -n             ne compile ni l'app ni le test : reprend ceux de la dernière fois
#   -d <dossier>   DerivedData (défaut : $TMPDIR/wheres-surfaces-dd ; l'app y est signée « à la main », voir plus bas)
#   -l <fichier>   une autre liste, une ligne par scène : nom|app ou test|vue ou méthode|réglages
#   -p <port>      l'app lit le faux site de ce port, à lancer à côté (défaut : le vrai guide, en invité)
#   -L             montre la liste et s'arrête
#   -r             désinstalle l'app d'abord : l'écran d'accueil perd nos widgets, l'app perd ses données
#   après « -- »   arguments passés tels quels à l'app, scènes « app » seulement
#
# Réglages d'une scène « test » : PLANCHE=pleine|une|vide|perdue TOUR=marche|presque|fini|perime|double FOND=clair|sombre
# STYLES=clair,sombre,teinte,transparent POSITION=lat,lon ou « non ». Ceux d'une scène « app » sont ses arguments.
# Un échec laisse <scène>-echec.png et <scène>-arbre-*.txt : l'étiquette qui a changé s'y lit.
# L'app est signée sans équipe (« - ») et non sans signature, comme dans recette-ame.sh : sans elle, le trousseau partagé refuse la planche aux widgets.
# Bash 3.2 (celui de macOS) : ni tableau associatif, ni mapfile.
set -u
ICI=$(cd "$(dirname "$0")" && pwd -P); IOS=$(dirname "$ICI"); DEPOT=$(cd "$IOS/../.." && pwd -P)
APP=coffee.wheres.app
LIEGE=50.6413823,5.5700987 # devant un café du guide
SORTIE=; COMPILER=1; DD="${TMPDIR:-/tmp}/wheres-surfaces-dd"; LISTE=; PORT=; MONTRER=; VIDER=

scenes() {
  cat <<LISTE
appli-widgets|app|widgets|
appli-widgets-sombre|app|widgets:sombre|
appli-widgets-teinte|app|widgets:teinte|
appli-stickers|app|stickers|
appli-stickers-sombre|app|stickers:sombre|
appli-stickers-teinte|app|stickers:teinte|
appli-verrouille|app|verrouille|
appli-tour|app|tour|
appli-tour-sombre|app|tour:sombre|
appli-imessage|app|imessage|
appli-imessage-sombre|app|imessage:sombre|
appli-partage|app|partage|
permission|test|testPermission|
galerie|test|testGalerie|PLANCHE=pleine
galerie-sombre|test|testGalerie|PLANCHE=pleine FOND=sombre
accueil|test|testAccueil|PLANCHE=pleine
accueil-une|test|testAccueil|PLANCHE=une STYLES=clair
accueil-vide|test|testAccueil|PLANCHE=vide STYLES=clair,sombre POSITION=non
accueil-perdue|test|testAccueil|PLANCHE=perdue STYLES=clair
liens|test|testLiens|
verrou|test|testVerrou|PLANCHE=pleine
verrou-vide|test|testVerrou|PLANCHE=vide STYLES=clair POSITION=non
ilot|test|testTour|TOUR=marche
ilot-sombre|test|testTour|TOUR=marche FOND=sombre
ilot-presque|test|testTour|TOUR=presque
ilot-fini|test|testTour|TOUR=fini
ilot-perime|test|testTour|TOUR=perime
ilot-double|test|testTour|TOUR=double
avis|test|testAvis|
raccourcis|test|testRaccourcis|
partage|test|testPartage|SITE=actif
messages|test|testMessages|PLANCHE=pleine
messages-sombre|test|testMessages|PLANCHE=pleine FOND=sombre
messages-vide|test|testMessages|PLANCHE=vide
messages-perdue|test|testMessages|PLANCHE=perdue
LISTE
}

mourir() { echo "recette : $*" >&2; exit 1; }
aide() { sed -n '2,/^set -u/p' "$0" | sed -e '$d' -e 's/^# \{0,1\}//'; }

while getopts "o:nd:l:p:rLh" o; do
  case $o in
    o) SORTIE=$OPTARG ;; n) COMPILER= ;; d) DD=$OPTARG ;; l) LISTE=$OPTARG ;; p) PORT=$OPTARG ;; r) VIDER=1 ;; L) MONTRER=1 ;;
    h) aide; exit 0 ;; *) aide >&2; exit 2 ;;
  esac
done
shift $((OPTIND - 1))
[ -z "$LISTE" ] || [ -r "$LISTE" ] || mourir "liste illisible : $LISTE"
lire() { if [ -n "$LISTE" ]; then grep -v -e '^ *#' -e '^ *$' "$LISTE"; else scenes; fi; }
[ -z "$MONTRER" ] || { lire; exit 0; }

[ $# -gt 0 ] || { aide >&2; exit 2; }
SIM=$1; shift
VOULUS=(); while [ $# -gt 0 ] && [ "$1" != "--" ]; do VOULUS+=("$1"); shift; done
[ $# -eq 0 ] || shift
PLUS=("$@") # après « -- »
command -v xcrun >/dev/null || mourir "il faut un Mac avec Xcode"

voulu() { # rien de demandé : toutes
  [ ${#VOULUS[@]} -eq 0 ] && return 0
  local v; for v in "${VOULUS[@]}"; do case $1 in "$v"*) return 0 ;; esac; done
  return 1
}
CHOIX=$(lire | while IFS= read -r ligne; do voulu "${ligne%%|*}" && printf '%s\n' "$ligne"; done)
[ -n "$CHOIX" ] || mourir "aucune scène de ce nom (voir -L)"
if printf '%s\n' "$CHOIX" | grep -q '^[^|]*|test|'; then TESTS=1; else TESTS=; fi

UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
found = [d for runtime, ds in sorted(json.load(sys.stdin)["devices"].items()) for d in ds if "iOS" in runtime and sys.argv[1] in (d["udid"], d["name"])]
print(found[-1]["udid"] if found else "")' "$SIM")
[ -n "$UDID" ] || mourir "simulateur introuvable : $SIM (xcrun simctl list devices available)"

[ -n "$SORTIE" ] || SORTIE="${TMPDIR:-/tmp}/wheres-surfaces-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$SORTIE" && SORTIE=$(cd "$SORTIE" && pwd -P) || exit 1
case "$SORTIE/" in "$DEPOT"/*) rmdir "$SORTIE" 2>/dev/null; mourir "les captures montrent une planche et un tour inventés : pas dans le dépôt" ;; esac
mkdir -p "$DD" && DD=$(cd "$DD" && pwd -P) || exit 1

BATI="$DD/Build/Products/Debug-iphonesimulator/App.app"
PROJET="$DD/projet/Surfaces.xcodeproj"; ESSAI="$DD/essai"
echouer() { grep -E 'error:' "$1" | sort -u | head -20 >&2; mourir "$2 (journal : $1)"; }
if [ -n "$COMPILER" ]; then
  [ -d "$DEPOT/mobile/node_modules" ] && [ -f "$IOS/App/CapApp-SPM/Package.swift" ] || mourir "d'abord : cd mobile && npm ci && npx cap sync ios"
  echo "Compilation de l'app (journal : $DD/app-build.log)"
  xcodebuild -project "$IOS/App/App.xcodeproj" -scheme App -configuration Debug -destination "id=$UDID" -derivedDataPath "$DD" \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM= PROVISIONING_PROFILE_SPECIFIER= COMPILER_INDEX_STORE_ENABLE=NO build >"$DD/app-build.log" 2>&1 \
    || echouer "$DD/app-build.log" "la compilation de l'app a échoué"
  if [ -n "$TESTS" ]; then
    echo "Compilation du test (journal : $DD/test-build.log)"
    python3 -B "$ICI/surfaces/projet.py" "$DD/projet" >/dev/null || mourir "le projet de test n'a pas été engendré"
    xcodebuild -project "$PROJET" -scheme Surfaces -destination "id=$UDID" -derivedDataPath "$ESSAI" build-for-testing >"$DD/test-build.log" 2>&1 \
      || echouer "$DD/test-build.log" "la compilation du test a échoué"
  fi
fi
[ -d "$BATI" ] || mourir "pas d'app compilée dans $DD (relancer sans -n)"
[ -z "$TESTS" ] || [ -d "$PROJET" ] || mourir "pas de test compilé dans $DD (relancer sans -n)"

ALLUME=; SITE=
ranger() {
  trap - EXIT INT TERM
  [ -z "$SITE" ] || kill "$SITE" 2>/dev/null
  xcrun simctl terminate "$UDID" $APP >/dev/null 2>&1
  if [ -n "$ALLUME" ]; then xcrun simctl shutdown "$UDID"; else xcrun simctl ui "$UDID" appearance light >/dev/null 2>&1; fi # éteint avant, éteint après
}
trap ranger EXIT; trap 'exit 130' INT TERM

xcrun simctl list devices booted | grep -q "$UDID" || ALLUME=1
xcrun simctl bootstatus "$UDID" -b >/dev/null || mourir "le simulateur ne démarre pas"
[ -z "$VIDER" ] || xcrun simctl uninstall "$UDID" $APP
xcrun simctl install "$UDID" "$BATI" || mourir "installation refusée"
ARGS=(-wc.v3.resume 0); [ -z "$PORT" ] || ARGS=("${ARGS[@]}" -WCAPIBase "http://127.0.0.1:$PORT" -WCStampBase "http://127.0.0.1:$PORT")

FAITS=0; RATES=0; ABSENTS=
rate() { echo "  $1"; RATES=$((RATES + 1)); }

montrer_app() { # nom, vue, arguments : une image par page ; SurfacesGalerie écrit combien il y en a, une fois la page à l'écran
  local nom=$1 vue=$2 page=1 pages=1 suffixe etat="$SORTIE/pages.txt"
  shift 2
  while [ "$page" -le "$pages" ]; do
    xcrun simctl terminate "$UDID" $APP >/dev/null 2>&1
    : >"$etat"
    xcrun simctl launch "$UDID" $APP "${ARGS[@]}" -WCSurface "$vue" -WCSurfacePage "$page" -WCSurfaceEtat "$etat" "$@" ${PLUS[@]+"${PLUS[@]}"} >/dev/null || { rate "$nom : l'app ne démarre pas"; return; }
    for _ in $(seq 60); do [ ! -s "$etat" ] || break; sleep 0.5; done
    pages=$(tr -cd 0-9 <"$etat"); rm -f "$etat"
    [ -n "$pages" ] || { rate "$nom : pas de galerie (build Debug ? SurfacesReglages posé dans ShellView ?)"; return; }
    [ "$pages" -gt 0 ] || { echo "  $nom : pas de vue seule dans l'app"; ABSENTS="$ABSENTS $nom"; return; }
    sleep 1.5
    suffixe=; [ "$pages" -eq 1 ] || suffixe="-$page"
    if xcrun simctl io "$UDID" screenshot --type=png "$SORTIE/$nom$suffixe.png" >/dev/null 2>&1; then FAITS=$((FAITS + 1)); else rate "$nom$suffixe : capture refusée"; fi
    page=$((page + 1))
  done
  echo "  $nom"
}

images() { find "$SORTIE" -maxdepth 1 -name '*.png' | wc -l | tr -d ' '; }
piloter() { # nom, méthode, réglages
  local nom=$1 methode=$2 mot fond=light position=$LIEGE journal="$SORTIE/$1.log" avant site=
  shift 2
  local envoi; envoi=("TEST_RUNNER_WC_NOM=$nom" "TEST_RUNNER_WC_SORTIE=$SORTIE")
  for mot in "$@"; do case $mot in POSITION=*) position=${mot#*=} ;; FOND=sombre) fond=dark ;; SITE=*) site=${mot#*=} ;; *) envoi+=("TEST_RUNNER_WC_$mot") ;; esac; done
  xcrun simctl terminate "$UDID" $APP >/dev/null 2>&1
  if [ "$position" = non ]; then xcrun simctl privacy "$UDID" revoke location $APP; else
    xcrun simctl privacy "$UDID" grant location $APP; xcrun simctl location "$UDID" set "$position"; fi >/dev/null 2>&1
  xcrun simctl ui "$UDID" appearance $fond >/dev/null 2>&1 # XCUIDevice.appearance reste sans effet sur certains simulateurs
  if [ -n "$site" ]; then # le membre inventé de recette-ame.sh
    python3 -B "$ICI/faux-site.py" 8791 "$site" --vraies-photos --sans-fichier >"$SORTIE/faux-site.log" 2>&1 & SITE=$!
    for _ in $(seq 120); do curl -fsS -m 5 http://127.0.0.1:8791/recette/reperes.json >/dev/null 2>&1 && break; sleep 0.5; done
    envoi+=("TEST_RUNNER_WC_CAFE=$(curl -fsS -m 5 http://127.0.0.1:8791/recette/reperes.json | python3 -c 'import json, sys; print(json.load(sys.stdin)["fiche"])')")
  fi
  avant=$(images)
  rm -rf "${SORTIE:?}/${nom:?}.xcresult" # xcodebuild refuse d'écrire sur l'ancien
  if env "${envoi[@]}" xcodebuild test-without-building -project "$PROJET" -scheme Surfaces -destination "id=$UDID" -derivedDataPath "$ESSAI" \
    -parallel-testing-enabled NO -test-timeouts-enabled YES -resultBundlePath "$SORTIE/$nom.xcresult" "-only-testing:Surfaces/SurfacesTests/$methode" >"$journal" 2>&1 </dev/null; then
    rm -rf "${SORTIE:?}/${nom:?}.xcresult"; rm -f "$journal"; echo "  $nom"
  else
    rate "$nom : $(sed -n 's/.*error: [^:]*: *//p' "$journal" | head -1) (voir $nom-echec.png, $nom-arbre-*.txt, $nom.log)"
  fi
  [ -z "$SITE" ] || { kill "$SITE"; wait "$SITE"; } 2>/dev/null; SITE=
  FAITS=$((FAITS + $(images) - avant))
}

while IFS='|' read -r nom genre cible reglages <&3; do
  # shellcheck disable=SC2086 # les réglages d'une ligne se séparent aux espaces
  case $genre in
    app) montrer_app "$nom" "$cible" $reglages ;;
    test) piloter "$nom" "$cible" $reglages ;;
    *) rate "$nom : genre inconnu « $genre » (app ou test)" ;;
  esac
done 3<<FIN
$CHOIX
FIN
echo "$FAITS images dans $SORTIE"
[ -z "$ABSENTS" ] || echo "Sans image, vue pas encore dans la cible App (SURFACES_TOUR et SURFACES_MESSAGES, dans SurfacesGalerie.swift) :$ABSENTS"
[ $RATES -eq 0 ] || { echo "$RATES à revoir" >&2; exit 1; }
