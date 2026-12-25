#!/bin/bash
# Builds build/SOR.xcarchive without any certificate, on GitHub's Macs (.github/workflows/ios.yml).
# Every run there is a brand-new Mac: signing at this point would make Apple create another development certificate each
# time, until the account hits its limit. So the app gets a plain local signature that carries its entitlements, and
# Apple's real distribution signature is put on when it's exported (tools/ci/upload.sh).
#   tools/ci/archive.sh <build number>
set -euo pipefail
cd "$(dirname "$0")/../.."
TEAM="$(sed -n 's/^DEVELOPMENT_TEAM = *//p' Config.xcconfig)"
xcodegen generate
rm -rf build/SOR.xcarchive
tools/ci/xcodebuild.sh -project SOR.xcodeproj -scheme SOR -configuration Release -destination 'generic/platform=iOS' \
  -archivePath build/SOR.xcarchive CURRENT_PROJECT_VERSION="$1" CODE_SIGNING_ALLOWED=NO AppIdentifierPrefix="$TEAM." archive

APP=build/SOR.xcarchive/Products/Applications/SOR.app
sign() { # what's inside first, then the app around it
  sed "s/\$(AppIdentifierPrefix)/$TEAM./g" "$2" > build/signing.entitlements
  codesign --force --sign - --entitlements build/signing.entitlements --generate-entitlement-der "$1"
}
for f in "$APP"/Frameworks/*; do [ -e "$f" ] && codesign --force --sign - "$f"; done
sign "$APP/PlugIns/SORWidget.appex" SORWidget/SORWidget.entitlements
sign "$APP" SOR/SOR.entitlements

# The app and its widget share data through this keychain group: without the team in front of it the widget is empty
for p in "$APP" "$APP/PlugIns/SORWidget.appex"; do
  got="$(/usr/libexec/PlistBuddy -c 'Print :SORKeychainGroup' "$p/Info.plist")"
  [ "$got" = "$TEAM.org.systemoverload.team.shared" ] || { echo "::error::Wrong keychain group in $p: $got"; exit 1; }
done
echo "Archived $(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Info.plist") ($1)"
