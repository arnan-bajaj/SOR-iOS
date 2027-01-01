#!/bin/bash
# Opens Home and the Timeline in the Simulator with the demo's made-up data: does it run, and what does it look like?
# The pictures go into the log as text, because that's all a cloud session can read back. Get one out with:
#   sed -n '/BEGIN light/,/END light/p' log.txt | grep -v 'PICTURE' | sed 's/^[^ ]*Z //' | base64 -d > light.jpg
#   tools/ci/screens.sh <SOR.app built for the Simulator>
set -euo pipefail
ID=org.systemoverload.team
PHONE="$(xcrun simctl list devices available | grep -E 'iPhone [0-9]+ Pro Max' | tail -1 | grep -oE '[0-9A-F-]{36}')"
xcrun simctl boot "$PHONE"
xcrun simctl bootstatus "$PHONE" -b >/dev/null
xcrun simctl install "$PHONE" "$1"
picture() { # what's on the screen, as text
  name="$1"
  xcrun simctl io "$PHONE" screenshot "build/$name.png" >/dev/null 2>&1
  sips -Z 1300 -s format jpeg -s formatOptions 70 "build/$name.png" --out "build/$name.jpg" >/dev/null
  echo "PICTURE BEGIN $name"; base64 -b 1000 -i "build/$name.jpg"; echo "PICTURE END $name"
}
shoot() { # name, light or dark, text size, then what to start the app with
  name="$1"; xcrun simctl ui "$PHONE" appearance "$2"; xcrun simctl ui "$PHONE" content_size "$3"; shift 3
  xcrun simctl terminate "$PHONE" $ID 2>/dev/null || true
  pid="$(xcrun simctl launch "$PHONE" $ID -demo "$@" | awk '{print $NF}')"
  sleep 12
  kill -0 "$pid" 2>/dev/null || { echo "::error::The app closed by itself ($name)"; exit 1; }
  picture "$name"
}
# The app icon: which picture each look gets (the App Store's is the plain 1024), and the Home Screen in both themes
xcrun assetutil --info "$1/Assets.car" | python3 -c 'import json,sys
for r in json.load(sys.stdin):
    if r.get("AssetType") == "Icon Image": print("ICON", r.get("Name"), r.get("PixelWidth"), r.get("Appearance", "any"), r.get("RenditionName"))' | sort -u
for look in light dark; do
  xcrun simctl ui "$PHONE" appearance $look; sleep 6
  picture "icon$look"
done
shoot home light large
shoot homedark dark extra-small
shoot homemetal light large -look metal
shoot tasks light large -tab tasks
shoot meetings light large -tab meetings
shoot create light large -tab create
shoot timeline light large -openNative timeline
shoot board light large -openNative board -column milestones
shoot milestone dark large -openNative task:t5
