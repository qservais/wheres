#!/bin/bash
# Archive l'app iPhone, la signe et l'envoie à TestFlight. Le même script sur un Mac et sur GitHub (.github/workflows/mobile.yml).
#   testflight.sh <clé .p8> <dossier de travail> [--sans-envoi]   (--sans-envoi : s'arrête à un .ipa signé, rien ne part chez Apple)
# Attend ASC_KEY_ID, ASC_ISSUER_ID et APPLE_TEAM_ID, après `npm ci` et `npx cap sync ios`.
set -euo pipefail
KEY=$1 OUT=$2 MODE=${3:-}
: "${ASC_KEY_ID:?}" "${ASC_ISSUER_ID:?}" "${APPLE_TEAM_ID:?}"
SCRIPTS=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$OUT"
cd "$SCRIPTS/../ios/App"

# TestFlight refuse deux builds avec le même numéro : le dernier reçu par Apple, plus un.
BUILD=$(node "$SCRIPTS/numero-build.mjs" "$KEY")
echo "Build iPhone $BUILD"
# Archive sans profil : la signature automatique y exige un profil de développement, donc un iPhone enregistré chez Apple.
# La signature locale (« - ») ne sert qu'à transporter les droits de l'app ; l'export signe pour l'App Store.
xcodebuild -quiet -project App.xcodeproj -scheme App -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$OUT/dd" -archivePath "$OUT/App.xcarchive" \
  CODE_SIGNING_ALLOWED=NO CURRENT_PROJECT_VERSION="$BUILD" archive
APP="$OUT/App.xcarchive/Products/Applications/App.app"
# Hors d'Xcode, personne ne remplace le préfixe d'équipe dans les droits.
for f in App/App Shared/Extension; do sed "s/\$(AppIdentifierPrefix)/$APPLE_TEAM_ID./" "$f.entitlements" > "$OUT/$(basename "$f").entitlements"; done
for x in CafeWidget CafeStickers; do codesign --force --sign - --entitlements "$OUT/Extension.entitlements" "$APP/PlugIns/$x.appex"; done
codesign --force --sign - --entitlements "$OUT/App.entitlements" "$APP"
cp ExportOptions.plist "$OUT/ExportOptions.plist"
plutil -replace teamID -string "$APPLE_TEAM_ID" "$OUT/ExportOptions.plist"
[ "$MODE" = --sans-envoi ] && plutil -replace destination -string export "$OUT/ExportOptions.plist"
# Signature automatique : la clé App Store Connect crée certificat et profil au besoin.
xcodebuild -exportArchive -archivePath "$OUT/App.xcarchive" \
  -exportOptionsPlist "$OUT/ExportOptions.plist" -exportPath "$OUT/export" \
  -allowProvisioningUpdates -authenticationKeyPath "$KEY" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID"
