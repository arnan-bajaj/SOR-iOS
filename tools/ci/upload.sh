#!/bin/bash
# Signs build/SOR.xcarchive with Apple's cloud certificate, checks it, and uploads it to TestFlight.
# Needs ASC_KEY_ID and ASC_KEY (the text of AuthKey_<id>.p8, an App Store Connect API key with the Admin role).
set -euo pipefail
cd "$(dirname "$0")/../.."
ISSUER="${ASC_ISSUER_ID:-$(sed -n 's/^ISSUER="${ASC_ISSUER_ID:-\(.*\)}"$/\1/p' release.sh)}"
TEAM="$(sed -n 's/^DEVELOPMENT_TEAM = *//p' Config.xcconfig)"
DIR="$(mktemp -d)"; trap 'rm -rf "$DIR"' EXIT
(umask 077; printf '%s\n' "$ASC_KEY" > "$DIR/key.p8")
AUTH=(-allowProvisioningUpdates -authenticationKeyPath "$DIR/key.p8" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ISSUER")

# First to a file, to look at what Apple signed: a missing entitlement would quietly turn off push, links or the widget
cp ExportOptions.plist "$DIR/check.plist"
/usr/libexec/PlistBuddy -c 'Set :destination export' "$DIR/check.plist"
tools/ci/xcodebuild.sh -exportArchive -archivePath build/SOR.xcarchive -exportOptionsPlist "$DIR/check.plist" -exportPath "$DIR/ipa" "${AUTH[@]}"
unzip -q "$DIR"/ipa/*.ipa -d "$DIR/app"
APP="$DIR/app/Payload/SOR.app"
codesign -d --entitlements - --xml "$APP" > "$DIR/app.plist" 2>/dev/null
codesign -d --entitlements - --xml "$APP/PlugIns/SORWidget.appex" > "$DIR/widget.plist" 2>/dev/null
need() { grep -q "$2" "$1" || { echo "::error::The signed app is missing $2, so it wasn't uploaded"; exit 1; }; }
need "$DIR/app.plist" '<string>production</string>' # push
need "$DIR/app.plist" 'applinks:team.systemoverload.org'
need "$DIR/app.plist" "$TEAM.org.systemoverload.team.shared"
need "$DIR/widget.plist" "$TEAM.org.systemoverload.team.shared"

tools/ci/xcodebuild.sh -exportArchive -archivePath build/SOR.xcarchive -exportOptionsPlist ExportOptions.plist -exportPath "$DIR/upload" "${AUTH[@]}"
echo "Uploaded. It shows up in App Store Connect › TestFlight after Apple processes it (usually 5–30 minutes)."
