#!/bin/bash
# The App Store's header and search results images, from the app as it is now: takes the pictures in the Simulator with the
# demo's made-up data, then draws the banners (tools/make-banners.swift). GitHub's Macs run it (.github/workflows/store-images.yml).
# The pictures go into the log as text, like tools/ci/screens.sh. Get one out with:
#   sed -n '/PICTURE BEGIN header.png$/,/PICTURE END header.png$/p' log.txt | grep -v PICTURE | sed 's/^[^ ]*Z //' | base64 -d > header.png
#   tools/store-images.sh <SOR.app built for the Simulator>
set -euo pipefail
cd "$(dirname "$0")/.."
ID=org.systemoverload.team
OUT=AppStore/banner-shots
mkdir -p "$OUT"
PHONE="$(xcrun simctl list devices available | grep -E 'iPhone [0-9]+ Pro Max' | tail -1 | grep -oE '[0-9A-F-]{36}')"
# The demo's meeting is on around the current hour, in Pacific time. A Saturday morning makes the clock in
# the picture, the greeting and the meeting's hours agree. Only on GitHub's Macs, which are thrown away afterwards
if [ "${GITHUB_ACTIONS:-}" = true ]; then
  sudo systemsetup -settimezone America/Los_Angeles >/dev/null 2>&1 || true
  sudo systemsetup -setusingnetworktime off >/dev/null 2>&1 || true
  real=$(date +%s); start=$SECONDS
  trap 'sudo date -u -r $((real + SECONDS - start)) +%m%d%H%M%Y.%S | xargs sudo date -u >/dev/null' EXIT
  sudo date 010209412027 >/dev/null
fi
date
xcrun simctl boot "$PHONE"
xcrun simctl bootstatus "$PHONE" -b >/dev/null
xcrun simctl install "$PHONE" "$1"
xcrun simctl ui "$PHONE" appearance dark
xcrun simctl status_bar "$PHONE" override --time 9:41 --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100
shoot() { # name, then what to start the app with
  name="$1"; shift
  xcrun simctl terminate "$PHONE" $ID 2>/dev/null || true
  xcrun simctl launch "$PHONE" $ID -demo -screenshots "$@" >/dev/null
  sleep 12
  xcrun simctl io "$PHONE" screenshot --type=png --mask=alpha "$OUT/$name.png" >/dev/null 2>&1
  sips -g pixelWidth -g pixelHeight "$OUT/$name.png" | tail -2
}
shoot home
shoot signups -tab meetings -page signups
shoot tasks -tab tasks
shoot milestones -openNative board -column milestones
shoot timeline -openNative timeline
shoot mine -openNative mine
picture() { echo "PICTURE BEGIN $(basename "$1")"; base64 -b 1000 -i "$1"; echo "PICTURE END $(basename "$1")"; }
for f in "$OUT"/*.png; do picture "$f"; done
for pair in ${PAIRS:-signups:milestones}; do
  swift tools/make-banners.swift AppStore "${pair%:*}" "${pair#*:}"
  cp AppStore/header.png "build/header-${pair%:*}.png"; cp AppStore/search-results.png "build/search-${pair#*:}.png"
done
for f in build/header-*.png build/search-*.png; do picture "$f"; done
