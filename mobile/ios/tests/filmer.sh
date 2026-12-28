#!/bin/bash
# Filme un scénario sur un simulateur, le coupe et le compresse avec les seuls outils d'un Mac : H.264, moins de 8 Mo.
#
#   mobile/ios/tests/filmer.sh -o /tmp/passeport.mp4 "iPhone 18 Pro" -- "wait:3000;tab:Passeport;wait:4000"     # étapes de -WCScript, app Debug déjà installée
#   mobile/ios/tests/filmer.sh -o /tmp/ilot.mp4 -c 12 -t 20 <udid> -x mobile/ios/tests/recette-surfaces.sh -n <udid> ilot      # n'importe quelle commande
#
#   -o <fichier>   la vidéo (.mp4), hors du dépôt
#   -c <secondes>  coupe le début, compté depuis le départ du scénario (défaut 0 : ce qui précède le départ est toujours coupé)
#   -t <secondes>  durée gardée (défaut : jusqu'à la fin du scénario)
#   -m <Mo>        taille à ne pas dépasser (défaut 8)
#   -k             garde aussi l'original, à côté (.brut.mov)
#   « -- » étapes [arguments de l'app]   les étapes de recette-ame.sh, puis des arguments en plus (-WCAPIBase http://127.0.0.1:8765…)
#   -x commande…                         filme pendant qu'elle tourne
#
# Le simulateur doit être allumé. Aucun ffmpeg : simctl filme, avconvert coupe et compresse. Bash 3.2.
set -u
DEPOT=$(cd "$(dirname "$0")/../../.." && pwd -P)
APP=coffee.wheres.app
SORTIE=; COUPE=0; DUREE=; MAX=8; GARDER=
mourir() { echo "filmer : $*" >&2; exit 1; }
aide() { sed -n '2,/^set -u/p' "$0" | sed -e '$d' -e 's/^# \{0,1\}//'; }
nombre() { printf '%s' "$1" | grep -Eq '^[0-9]+([.][0-9]+)?$' || mourir "nombre attendu : $1"; }

while getopts "o:c:t:m:kh" o; do
  case $o in
    o) SORTIE=$OPTARG ;; c) COUPE=$OPTARG ;; t) DUREE=$OPTARG ;; m) MAX=$OPTARG ;; k) GARDER=1 ;;
    h) aide; exit 0 ;; *) aide >&2; exit 2 ;;
  esac
done
shift $((OPTIND - 1))
[ $# -ge 3 ] || { aide >&2; exit 2; }
SIM=$1; GENRE=$2; shift 2
case $GENRE in --|-x) ;; *) mourir "après le simulateur : « -- » et des étapes, ou « -x » et une commande" ;; esac
nombre "$COUPE"; nombre "$MAX"; [ -z "$DUREE" ] || nombre "$DUREE"
case $SORTIE in *.mp4) ;; *) mourir "-o <fichier>.mp4" ;; esac
mkdir -p "$(dirname "$SORTIE")" || exit 1
SORTIE=$(cd "$(dirname "$SORTIE")" && pwd -P)/$(basename "$SORTIE")
case $SORTIE in "$DEPOT"/*) rmdir "$(dirname "$SORTIE")" 2>/dev/null; mourir "les vidéos ne vont pas dans le dépôt" ;; esac
command -v avconvert >/dev/null || mourir "avconvert manque (macOS 13 ou plus récent)"

UDID=$(xcrun simctl list devices booted -j | python3 -c '
import json, sys
found = [d["udid"] for ds in json.load(sys.stdin)["devices"].values() for d in ds if sys.argv[1] in (d["udid"], d["name"])]
print(found[-1] if found else "")' "$SIM")
[ -n "$UDID" ] || mourir "simulateur éteint ou introuvable : $SIM (xcrun simctl boot…)"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/filmer.XXXXXX") || exit 1
BRUT="$TMP/brut.mov"; FILM=; JOURNAL=
arreter() { # l'interruption clôt le fichier ; un autre signal le laisserait illisible
  [ -n "$FILM" ] || return 0
  kill -INT "$FILM" 2>/dev/null
  for _ in $(seq 60); do kill -0 "$FILM" 2>/dev/null || break; sleep 0.5; done
  kill -9 "$FILM" 2>/dev/null; wait "$FILM" 2>/dev/null; FILM=
}
ranger() { # les fichiers un par un : le dossier est à nous, il ne contient rien d'autre
  trap - EXIT INT TERM
  arreter; [ -z "$JOURNAL" ] || kill "$JOURNAL" 2>/dev/null
  rm -f "$BRUT" "$TMP/film.mp4" "$TMP/film.log" "$TMP/app.log" "$TMP/conv.log"; rmdir "$TMP" 2>/dev/null
}
trap ranger EXIT; trap 'exit 130' INT TERM
maintenant() { python3 -c 'import time; print("%.2f" % time.time())'; }
calcul() { python3 -c 'import sys; a, b = float(sys.argv[1]), float(sys.argv[3]); print("%.2f" % max(0, a - b if sys.argv[2] == "-" else a + b))' "$@"; }

set -m # dans son propre groupe : sinon bash lui ferait ignorer l'interruption
xcrun simctl io "$UDID" recordVideo --codec h264 --force "$BRUT" >"$TMP/film.log" 2>&1 & FILM=$!
set +m
for _ in $(seq 60); do grep -q 'Recording started' "$TMP/film.log" && break; kill -0 "$FILM" 2>/dev/null || break; sleep 0.25; done
grep -q 'Recording started' "$TMP/film.log" || { cat "$TMP/film.log" >&2; mourir "simctl ne filme pas"; }
T0=$(maintenant); ETAT=0
if [ "$GENRE" = -x ]; then
  DEPART=$(maintenant); "$@" || ETAT=$?
else
  ETAPES=$1; shift
  : >"$TMP/app.log"
  xcrun simctl spawn "$UDID" log stream --style compact --predicate 'subsystem == "coffee.wheres.app"' >"$TMP/app.log" 2>/dev/null & JOURNAL=$!
  sleep 1
  xcrun simctl terminate "$UDID" $APP >/dev/null 2>&1
  DEPART=$(maintenant)
  xcrun simctl launch "$UDID" $APP -wc.v3.resume 0 -WCScript "$ETAPES;film-fini" "$@" >/dev/null || mourir "l'app ne démarre pas"
  ETAT=2; for _ in $(seq 240); do grep -q 'film-fini' "$TMP/app.log" && { ETAT=0; break; }; sleep 0.5; done
  [ $ETAT -eq 0 ] || echo "filmer : le pilote n'a pas fini en 2 minutes, vidéo à vérifier" >&2
fi
FIN=$(maintenant)
arreter
[ -s "$BRUT" ] || mourir "aucune vidéo : $(cat "$TMP/film.log")"

DEBUT=$(calcul "$(calcul "$DEPART" - "$T0")" + "$COUPE")
RESTE=$(calcul "$(calcul "$FIN" - "$T0")" - "$DEBUT")
# simctl n'écrit rien tant que l'écran ne bouge pas : le film peut finir avant le scénario. On ne borne donc la fin que si -t le demande vraiment.
FIN_IMPOSEE=(); [ -z "$DUREE" ] || [ "$(python3 -c 'import sys; print(int(float(sys.argv[1]) < float(sys.argv[2])))' "$DUREE" "$RESTE")" = 0 ] || FIN_IMPOSEE=(--duration "$DUREE")
DUREE=$(python3 -c 'import sys; print(min(float(x) for x in sys.argv[1:] if x))' "$RESTE" "$DUREE")
[ "$(python3 -c 'import sys; print(int(float(sys.argv[1]) > 0.2))' "$DUREE")" = 1 ] || mourir "il ne reste rien après la coupe de $COUPE s"
[ -z "$GARDER" ] || cp "$BRUT" "${SORTIE%.mp4}.brut.mov"

taille() { wc -c <"$1" | tr -d ' '; }
PLAFOND=$(python3 -c 'import sys; print(int(float(sys.argv[1]) * 1000000))' "$MAX")
FAIT=; DERNIER=
# Du plus fin au plus léger : le premier qui tient. Les préréglages HEVC sont écartés, un navigateur ne les lit pas toujours.
for reglage in PresetHighestQuality Preset1920x1080 Preset1280x720 Preset960x540 Preset640x480; do
  if ! avconvert --source "$BRUT" --preset "$reglage" --output "$TMP/film.mp4" --start "$DEBUT" ${FIN_IMPOSEE[@]+"${FIN_IMPOSEE[@]}"} --replace >"$TMP/conv.log" 2>&1; then DERNIER=$(tail -1 "$TMP/conv.log"); continue; fi
  LC_ALL=C grep -a -q avc1 "$TMP/film.mp4" || { DERNIER="$reglage n'a pas rendu du H.264"; continue; }
  DERNIER="$(taille "$TMP/film.mp4") octets avec $reglage"
  if [ "$(taille "$TMP/film.mp4")" -lt "$PLAFOND" ]; then FAIT=$reglage; break; fi
done
[ -n "$FAIT" ] || mourir "aucun réglage ne passe sous $MAX Mo ($DERNIER) : raccourcir avec -t"
mv "$TMP/film.mp4" "$SORTIE"
echo "$SORTIE : $(python3 -c 'import sys; print(("%.1f Mo" % (int(sys.argv[1]) / 1e6)).replace(".", ","))' "$(taille "$SORTIE")"), $DUREE s au plus, $FAIT"
exit $ETAT
