#!/bin/bash
# Recette visuelle sur un simulateur, à lancer sur le Mac : compile, installe, puis photographie chaque écran de la liste, dans de vrais cafés et
# avec un membre inventé (faux-site.py --vraies-photos). Rien ne s'écrit sur le site ; on y lit le guide, les photos, les dessins et le fond de carte.
#
#   mobile/ios/tests/recette-ame.sh "iPhone 17 Pro"                      # nom ou identifiant ; tous les écrans
#   mobile/ios/tests/recette-ame.sh <udid> passeport planche tampon      # seulement ceux dont le nom commence ainsi
#   mobile/ios/tests/recette-ame.sh -n -o /tmp/ax <udid> fiche -- -WCNow 2026-12-28T10:00:00Z -WCWidth 375 -WCHeight 647
#
#   -o <dossier>   où vont les images (défaut : un dossier daté sous $TMPDIR, jamais dans le dépôt)
#   -n             ne compile pas : reprend l'app de la dernière fois
#   -d <dossier>   DerivedData (défaut : $TMPDIR/wheres-recette-dd)
#   -l <fichier>   une autre liste, une ligne par écran : nom|variante|étapes de -WCScript|arguments en plus
#   -p <port>      port du faux site (défaut 8765)
#   -L             montre la liste et s'arrête
#   après « -- »   arguments passés tels quels à l'app
#
# Le script n'impose rien d'autre : taille du texte, contraste, « Réduire les animations », position et droits restent ceux du simulateur. Pour un tampon confirmé
# sur place, les donner avant : simctl privacy <udid> grant location coffee.wheres.app, puis simctl location <udid> set <lat>,<lon>.
# iOS demande aussi la position pour les widgets, par-dessus l'app : recette-surfaces.sh … permission y répond, après « grant » et non avant.
# {fiche}, {bon}, {vu} et {gagne} sont des slugs que le faux site choisit (/recette/reperes.json) : une fiche fournie, un café où un bon est valable,
# un café déjà visité, un café dont le tampon fait gagner un sticker.
# Bash 3.2 (celui de macOS) : ni tableau associatif, ni mapfile.
set -u
ICI=$(cd "$(dirname "$0")" && pwd -P); IOS=$(dirname "$ICI"); DEPOT=$(cd "$IOS/../.." && pwd -P)
APP=coffee.wheres.app
S=https://wheres.coffee/fr
SORTIE=; COMPILER=1; DD="${TMPDIR:-/tmp}/wheres-recette-dd"; LISTE=; PORT=8765; MONTRER=

ecrans() {
  cat <<LISTE
accueil|actif|wait:7000
accueil-milieu|actif|wait:3500;defiler:900;wait:1500
accueil-bas|actif|wait:3500;bas;wait:2000
accueil-selection|actif|wait:3500;scroll:selection;wait:1500
accueil-envies|actif|wait:3500;scroll:envies;wait:1500
accueil-quartiers|actif|wait:3500;scroll:quartiers;wait:1500
accueil-fin|actif|wait:3500;scroll:fin;wait:1500
accueil-comment|invite|wait:3500;scroll:comment;wait:1500
accueil-invite|invite|wait:3500
accueil-neuf|neuf|wait:3500
accueil-recherche|actif|wait:3500;scroll:recherche;wait:1500
accueil-filtres|actif|wait:3500;scroll:filtres;wait:1500
liste-envie|actif|wait:3000;push:matcha;wait:2500
liste-vide|actif|wait:3000;open:$S/explore/;wait:1500;query:zzzz;wait:2000
liste-quartier|actif|wait:3000;push:q=Centre;wait:2500
catalogue|actif|wait:3000;open:$S/explore/;wait:2500
catalogue-resultats|actif|wait:3000;open:$S/explore/;wait:1500;query:mug;wait:2000
barre-grain|actif|wait:3500;defiler:600;replier;wait:1500
barre-b|actif|wait:3500;tab:Passeport;wait:2500|-WCBarre B
barre-c|actif|wait:3500;tab:Passeport;wait:2500|-WCBarre C
barre-grain-b|actif|wait:3500;defiler:600;replier;wait:1500|-WCBarre B
barre-grain-c|actif|wait:3500;defiler:600;replier;wait:1500|-WCBarre C
fiche|actif|wait:3000;pushcafe:{fiche};wait:4000
fiche-bon|actif|wait:3000;pushcafe:{bon};wait:4000
fiche-horaires|actif|wait:3000;pushcafe:{fiche};wait:3500;scroll:horaires;wait:1500
fiche-prix|actif|wait:3000;pushcafe:{fiche};wait:3500;scroll:vue:prix;wait:1500
fiche-journal|actif|wait:3000;pushcafe:{vu};wait:3500;scroll:vue:journal;wait:2000
fiche-avis|actif|wait:3000;pushcafe:{fiche};wait:3500;scroll:avis;wait:1500
fiche-infos|actif|wait:3000;pushcafe:{fiche};wait:3500;scroll:y:620;wait:1500
fiche-habitues|actif|wait:3000;pushcafe:{fiche};wait:3500;scroll:habitues;wait:1500
fiche-alentours|actif|wait:3000;pushcafe:{fiche};wait:3500;scroll:alentours;wait:1500
fiche-liens|actif|wait:3000;pushcafe:{fiche};wait:3500;scroll:liens;wait:1500
fiche-fin|actif|wait:3000;pushcafe:{fiche};wait:3500;bas;wait:2000
fiche-galerie|actif|wait:3000;pushcafe:{fiche};wait:3500;scroll:act:photo;wait:1500
fiche-invite|invite|wait:3000;pushcafe:{fiche};wait:4000
carte|actif|wait:3000;tab:Carte;wait:7000
carte-cafe|actif|wait:3000;montrer:{fiche};wait:7000
passeport|actif|wait:3000;tab:Passeport;wait:4500
passeport-page|actif|wait:3000;tab:Passeport;wait:4500;scroll:page:avant;wait:2000
passeport-quartiers|actif|wait:3000;tab:Passeport;wait:4500;scroll:quartiers;wait:2000
passeport-tampons|actif|wait:3000;tab:Passeport;wait:4500;scroll:tampons;wait:2000
passeport-semaine|actif|wait:3000;tab:Passeport;wait:4500;scroll:semaine;wait:2000
passeport-villes|villes|wait:3000;tab:Passeport;wait:4500;scroll:villes;wait:2000
passeport-bas|actif|wait:3000;tab:Passeport;wait:4500;bas;wait:2000
passeport-invite|invite|wait:3000;tab:Passeport;wait:4500
passeport-neuf|neuf|wait:3000;tab:Passeport;wait:4500
passeport-unseul|unseul|wait:3000;tab:Passeport;wait:4500
passeport-premier|neuf|wait:3000;pushcafe:{fiche};wait:3000;tamponner;wait:3500;scroll:feuille:confirmer;wait:7000;scroll:feuille:passer;wait:1500;scroll:feuille:fermer;wait:1500;tab:Passeport;wait:4500
passeport-ville|villefinie|wait:3000;tab:Passeport;wait:4500
passeport-pleine|pleine|wait:3000;tab:Passeport;wait:4500
passeport-revelation|attente|wait:3000;tab:Passeport;wait:4500
passeport-panne|indispo|wait:3000;tab:Passeport;wait:4500
planche|actif|wait:3000;open:$S/passport/planche/;wait:4000
planche-neuf|neuf|wait:3000;open:$S/passport/planche/;wait:4000
planche-unseul|unseul|wait:3000;open:$S/passport/planche/;wait:4000
planche-pleine|pleine|wait:3000;open:$S/passport/planche/;wait:5000
planche-gagner|actif|wait:3000;open:$S/passport/planche/?filtre=a-gagner;wait:4000
planche-bas|actif|wait:3000;open:$S/passport/planche/;wait:3000;scroll:mystere;wait:1500
planche-detail|actif|wait:3000;open:$S/passport/planche/;wait:3000;scroll:sticker:quartier:liege:guillemins;wait:2500
planche-detail-whatsapp|actif|wait:3000;open:$S/passport/planche/;wait:3000;scroll:sticker:quartier:liege:guillemins;wait:2500|-WCWhatsApp YES
planche-detail-gagner|actif|wait:3000;open:$S/passport/planche/;wait:3000;scroll:sticker:quartier:liege:outremeuse;wait:2500
journal|actif|wait:3000;open:$S/passport/journal/;wait:4000
journal-cafes|actif|wait:3000;open:$S/passport/journal/?vue=cafes;wait:4000
mois|actif|wait:3000;open:$S/passport/mois/;wait:3500
annee|actif|wait:3000;open:$S/passport/annee/;wait:3500
document|actif|wait:3000;open:$S/passport/document/;wait:3500
remplir|actif|wait:3000;open:$S/passport/remplir/;wait:3500
tampon-ou|actif|wait:3000;stamp;wait:3000
tampon|actif|wait:3000;pushcafe:{gagne};wait:3000;tamponner;wait:3500
tampon-ticket|actif|wait:3000;pushcafe:{gagne};wait:3000;tamponner;wait:3500;scroll:feuille:confirmer;wait:7000
tampon-ticket-pose|actif|wait:3000;pushcafe:{gagne};wait:3000;tamponner;wait:3500;scroll:feuille:confirmer;wait:7000;scroll:feuille:passer;wait:1500
tampon-premier|neuf|wait:3000;pushcafe:{fiche};wait:3000;tamponner;wait:3500;scroll:feuille:confirmer;wait:7000
tampon-premier-pose|neuf|wait:3000;pushcafe:{fiche};wait:3000;tamponner;wait:3500;scroll:feuille:confirmer;wait:7000;scroll:feuille:passer;wait:1500
tampon-souvenir|actif|wait:3000;pushcafe:{gagne};wait:3000;tamponner;wait:3500;scroll:feuille:confirmer;wait:7000;scroll:feuille:passer;wait:1500;scroll:feuille:souvenir;wait:1500
tampon-stickers-revus|neuf|wait:3000;pushcafe:{fiche};wait:3000;tamponner;wait:3500;scroll:feuille:confirmer;wait:7000;scroll:feuille:passer;wait:1500;scroll:feuille:stickers;wait:2000
boutique|actif|wait:3000;tab:Boutique;wait:3500
boutique-stickers|actif|wait:3000;tab:Boutique;wait:3500;scroll:boutique:stickers;wait:1500
boutique-offres|actif|wait:3000;tab:Boutique;wait:3500;scroll:boutique:offres;wait:1500
boutique-invite|invite|wait:3000;tab:Boutique;wait:3500
echange|actif|wait:3000;tab:Boutique;wait:3000;echange:OFFRE-FILTRE;wait:2500
bons|actif|wait:3000;open:$S/passport/portefeuille/#bons;wait:3500
bon|actif|wait:3000;open:$S/passport/portefeuille/#bon-01ESSABN000000000000000001;wait:3500
moi|actif|wait:3000;moi;wait:3000
moi-invite|invite|wait:3000;moi;wait:3000
a-visiter|actif|wait:3000;visiter;wait:3500
a-visiter-vide|neuf|wait:3000;visiter;wait:3500
amis|actif|wait:3000;open:$S/profil/amis/;wait:3000
contributions|actif|wait:3000;open:$S/profil/contributions/;wait:3000
reglages|actif|wait:3000;open:$S/profil/parametres/;wait:3000
releve|actif|wait:3000;open:$S/passport/portefeuille/#releve;wait:3000
aide|actif|wait:3000;aide;wait:2500
connexion|invite|wait:3000;connexion;wait:2500
proposer|actif|wait:3000;ecrire:/fr/contribuer/;wait:3000
ville|actif|wait:3000;open:$S/belgique/liege/;wait:3500
classement|actif|wait:3000;open:$S/classement/;wait:3500
membre|actif|wait:3000;open:$S/membres/noe-fictif/;wait:3500
methode|actif|wait:3000;open:$S/methode/;wait:3000
gerant|gerant|wait:3000;open:$S/proprietaire/;wait:3500
gestion|gerant|wait:3000;open:$S/profil/gestion/;wait:3500
horsligne-accueil|horsligne|wait:4000;reseau:0;wait:2500
horsligne-muet|horsligne|wait:16500
horsligne-fiche|horsligne|wait:4000;pushcafe:{fiche};wait:4000
horsligne-fiche-coupe|horsligne|wait:4000;pushcafe:{fiche};wait:3000;reseau:0;wait:3500
horsligne-passeport|actif|wait:3000;tab:Passeport;wait:4500;reseau:0;wait:1500
kit|actif|wait:2500|-WCKit YES
LISTE
}

mourir() { echo "recette : $*" >&2; exit 1; }
aide() { sed -n '2,/^set -u/p' "$0" | sed -e '$d' -e 's/^# \{0,1\}//'; }

while getopts "o:nd:l:p:Lh" o; do
  case $o in
    o) SORTIE=$OPTARG ;; n) COMPILER= ;; d) DD=$OPTARG ;; l) LISTE=$OPTARG ;; p) PORT=$OPTARG ;; L) MONTRER=1 ;;
    h) aide; exit 0 ;; *) aide >&2; exit 2 ;;
  esac
done
shift $((OPTIND - 1))
[ -z "$LISTE" ] || [ -r "$LISTE" ] || mourir "liste illisible : $LISTE"
lire() { if [ -n "$LISTE" ]; then grep -v -e '^ *#' -e '^ *$' "$LISTE"; else ecrans; fi; }
[ -z "$MONTRER" ] || { lire; exit 0; }

[ $# -gt 0 ] || { aide >&2; exit 2; }
SIM=$1; shift
VOULUS=(); while [ $# -gt 0 ] && [ "$1" != "--" ]; do VOULUS+=("$1"); shift; done
[ $# -eq 0 ] || shift
PLUS=("$@") # après « -- »
command -v xcrun >/dev/null || mourir "il faut un Mac avec Xcode"

voulu() { # rien de demandé : tous
  [ ${#VOULUS[@]} -eq 0 ] && return 0
  local v; for v in "${VOULUS[@]}"; do case $1 in "$v"*) return 0 ;; esac; done
  return 1
}
CHOIX=$(lire | while IFS= read -r ligne; do voulu "${ligne%%|*}" && printf '%s\n' "$ligne"; done)
[ -n "$CHOIX" ] || mourir "aucun écran de ce nom (voir -L)"

# Le simulateur : son identifiant, ou son nom (le plus récent iOS qui le porte).
UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
found = [d for runtime, ds in sorted(json.load(sys.stdin)["devices"].items()) for d in ds if "iOS" in runtime and sys.argv[1] in (d["udid"], d["name"])]
print(found[-1]["udid"] if found else "")' "$SIM")
[ -n "$UDID" ] || mourir "simulateur introuvable : $SIM (xcrun simctl list devices available)"

BATI="$DD/Build/Products/Debug-iphonesimulator/App.app"
mkdir -p "$DD" || exit 1
if [ -n "$COMPILER" ]; then
  [ -d "$DEPOT/mobile/node_modules" ] && [ -f "$IOS/App/CapApp-SPM/Package.swift" ] || mourir "d'abord : cd mobile && npm ci && npx cap sync ios"
  echo "Compilation (journal : $DD/recette-build.log)"
  xcodebuild -project "$IOS/App/App.xcodeproj" -scheme App -configuration Debug -destination "id=$UDID" -derivedDataPath "$DD" CODE_SIGNING_ALLOWED=NO build >"$DD/recette-build.log" 2>&1 \
    || { grep -E 'error:' "$DD/recette-build.log" | sort -u | head -20 >&2; mourir "la compilation a échoué"; }
fi
[ -d "$BATI" ] || mourir "pas d'app compilée dans $DD (relancer sans -n)"

[ -n "$SORTIE" ] || SORTIE="${TMPDIR:-/tmp}/wheres-recette-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$SORTIE" && SORTIE=$(cd "$SORTIE" && pwd -P) || exit 1
case "$SORTIE/" in "$DEPOT"/*) mourir "les captures montrent des offres et des avis inventés sur de vrais cafés : pas dans le dépôt" ;; esac

BASE=http://127.0.0.1:$PORT; SITE=; FLUX=; ALLUME=
fermer_site() { [ -z "$SITE" ] || { kill "$SITE"; wait "$SITE"; } 2>/dev/null; SITE=; }
ranger() {
  trap - EXIT INT TERM
  fermer_site
  [ -z "$FLUX" ] || kill "$FLUX" 2>/dev/null
  xcrun simctl terminate "$UDID" $APP >/dev/null 2>&1
  [ -z "$ALLUME" ] || xcrun simctl shutdown "$UDID" # éteint avant, éteint après
}
trap ranger EXIT; trap 'exit 130' INT TERM

ouvrir_site() { # une variante neuve à chaque écran : le tampon de l'un ne se voit pas dans l'autre
  fermer_site
  python3 -B "$ICI/faux-site.py" "$PORT" "$1" --vraies-photos --sans-fichier >>"$SORTIE/faux-site.log" 2>&1 & SITE=$!
  [ "$1" != horsligne ] || { sleep 1; kill -0 "$SITE" 2>/dev/null || mourir "le faux site n'a pas démarré ($SORTIE/faux-site.log)"; return 0; }
  for _ in $(seq 120); do # la première fois, il lit tout le guide
    kill -0 "$SITE" 2>/dev/null || mourir "le faux site n'a pas démarré, port $PORT pris ? ($SORTIE/faux-site.log)"
    REPERES=$(curl -fsS -m 5 "$BASE/recette/reperes.json" 2>/dev/null) && return 0
    sleep 0.5
  done
  mourir "le faux site ne répond pas ($SORTIE/faux-site.log)"
}
remplir() { # {fiche} et les autres
  printf '%s' "$REPERES" | python3 -c '
import json, re, sys
marks = json.load(sys.stdin)
print(re.sub(r"\{(\w+)\}", lambda m: marks.get(m[1]) or sys.exit("repère inconnu ou absent de cette variante : " + m[0]), sys.argv[1]))' "$1"
}

xcrun simctl list devices booted | grep -q "$UDID" || ALLUME=1
xcrun simctl bootstatus "$UDID" -b >/dev/null || mourir "le simulateur ne démarre pas"
xcrun simctl install "$UDID" "$BATI" || mourir "installation refusée"
JOURNAL="$SORTIE/app.log"; : >"$JOURNAL"
xcrun simctl spawn "$UDID" log stream --style compact --predicate 'subsystem == "coffee.wheres.app"' >"$JOURNAL" 2>/dev/null & FLUX=$!

TOUR=0; PID=
jouer() { # étapes, puis arguments de l'app. Le pilote note chaque étape au journal ; la dernière, inconnue de lui, ne fait que dire qu'il a fini.
  local etapes=$1; shift
  # WC_LENT=3 : toutes les attentes triplées, pour un Mac chargé où l'app met une minute à s'ouvrir
  [ -z "${WC_LENT:-}" ] || etapes=$(printf '%s' "$etapes" | python3 -c 'import re, sys; k = float(sys.argv[1]); print(re.sub(r"wait:(\d+)", lambda m: "wait:%d" % (int(m[1]) * k), sys.stdin.read()), end="")' "$WC_LENT")
  TOUR=$((TOUR + 1))
  xcrun simctl terminate "$UDID" $APP >/dev/null 2>&1
  PID=$(xcrun simctl launch "$UDID" $APP -wc.v3.resume 0 -WCAPIBase "$BASE" -WCStampBase "$BASE" -WCScript "$etapes;recette-$TOUR-finie" "$@" ${PLUS[@]+"${PLUS[@]}"} | awk '{print $NF}')
  [ -n "$PID" ] || return 1
  for _ in $(seq "${WC_PATIENCE:-180}"); do # demi-secondes ; WC_PATIENCE=480 sur un Mac chargé
    grep -q "recette-$TOUR-finie" "$JOURNAL" && return 0
    kill -0 "$PID" 2>/dev/null || return 1
    sleep 0.5
  done
  return 2
}

FAITS=0; RATES=0
while IFS='|' read -r nom variante etapes args <&3; do
  if [ "$variante" = horsligne ]; then # d'abord en ligne, pour que le téléphone ait de quoi montrer
    ouvrir_site actif
    pas=$(remplir "$etapes") || { echo "  $nom : étapes impossibles"; RATES=$((RATES + 1)); continue; }
    jouer "$pas"
    ouvrir_site horsligne
  else
    ouvrir_site "$variante"
    pas=$(remplir "$etapes") || { echo "  $nom : étapes impossibles"; RATES=$((RATES + 1)); continue; }
  fi
  rm -f "$SORTIE/$nom.png" "$SORTIE/$nom-inachevee.png" # avec -o, l'image d'avant ne passe pas pour celle-ci
  # shellcheck disable=SC2086 # les arguments d'une ligne se séparent aux espaces
  jouer "$pas" $args; etat=$?
  image=$nom; [ $etat -ne 2 ] || image=$nom-inachevee # pilote resté en route : ce qu'on voit n'est pas l'écran demandé, son nom le dit
  if [ $etat -eq 1 ]; then echo "  $nom : l'app s'est arrêtée"; RATES=$((RATES + 1)); continue; fi
  if ! xcrun simctl io "$UDID" screenshot --type=png "$SORTIE/$image.png" >/dev/null 2>&1; then echo "  $nom : capture refusée"; RATES=$((RATES + 1)); continue; fi
  FAITS=$((FAITS + 1))
  if [ $etat -eq 2 ]; then echo "  $nom : le pilote n'a pas fini en 90 s, l'app est sans doute figée. Dernière étape : $(sed -n "s/.*perf script //p" "$JOURNAL" | tail -1). Image : $image.png"; RATES=$((RATES + 1)); else echo "  $nom"; fi
done 3<<FIN
$CHOIX
FIN
echo "$FAITS images dans $SORTIE"
[ $RATES -eq 0 ] || { echo "$RATES à revoir" >&2; exit 1; }
