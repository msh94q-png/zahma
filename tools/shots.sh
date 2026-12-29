#!/usr/bin/env bash
# Needs APP (the simulator build), ID (bundle id) and SCENES. Pictures go to shots/<iphone|ipad>-<scene>.png
set -e
mkdir -p shots
for D in "iphone:iPhone 1[67] Pro Max" "ipad:iPad Pro 13-inch"; do
  NAME=${D%%:*}
  UDID=$(xcrun simctl list devices available | grep -E "${D#*:}" | tail -1 | grep -oE "[0-9A-F-]{36}" || true)
  if [ -z "$UDID" ]; then   # newer Macs may list only newer phones
    TYPE="iPhone 17 Pro Max"; [ $NAME = ipad ] && TYPE="iPad Pro 13-inch (M5)"
    UDID=$(xcrun simctl create "store-$NAME" "$TYPE")
  fi
  echo "$NAME $UDID"
  xcrun simctl boot "$UDID" || true
  xcrun simctl bootstatus "$UDID" -b > /dev/null
  xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true
  xcrun simctl install "$UDID" "$APP"
  FIRST=25
  for S in $SCENES; do
    xcrun simctl terminate "$UDID" "$ID" 2>/dev/null || true
    SIMCTL_CHILD_SHOT=$S xcrun simctl launch "$UDID" "$ID" -AppleLanguages "(ar)" -AppleLocale ar_SA
    sleep $((FIRST + ${WAIT:-9})); FIRST=0
    xcrun simctl io "$UDID" screenshot "shots/$NAME-$S.png"
  done
  xcrun simctl shutdown "$UDID"
done
sips -g pixelWidth -g pixelHeight shots/*.png | grep pixel | sort | uniq -c
