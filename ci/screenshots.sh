#!/bin/bash
# Takes the App Store pictures in the iOS Simulator (run by .github/workflows/screenshots.yml).
# Usage: ci/screenshots.sh <path to Arqam.app> <output folder>
set -uo pipefail
APP="$1"; OUT="$2"
BUNDLE=com.elyas.arqam
KEYBOARD=com.elyas.arqam.keyboard
mkdir -p "$OUT"
LOG="$OUT/shots.log"

# Use the on-screen keyboard, not the Mac's keyboard.
defaults write com.apple.iphonesimulator ConnectHardwareKeyboard -bool false

# Newest simulator whose name starts with $1.
find_device() {
  xcrun simctl list devices available -j | python3 -c '
import json, sys
want = sys.argv[1]
devs = json.load(sys.stdin)["devices"]
for runtime in sorted(devs, reverse=True):
    if "iOS" not in runtime: continue
    for d in devs[runtime]:
        if d["name"].startswith(want):
            print(d["udid"]); sys.exit()
' "$1"
}

shoot() {   # udid folder lang screen...
  local udid=$1 dir=$2 lang=$3; shift 3
  mkdir -p "$dir"
  for screen in "$@"; do
    xcrun simctl launch --terminate-running-process "$udid" "$BUNDLE" \
      -shot "$screen" -AppleLanguages "($lang)" -AppleLocale "${lang}_OM" >> "$LOG" 2>&1
    if [ "$screen" = type ]; then sleep 13; else sleep 7; fi
    xcrun simctl io "$udid" screenshot "$dir/$screen.png" >> "$LOG" 2>&1
  done
}

run_device() {   # name-prefix folder full|short
  local udid; udid=$(find_device "$1")
  echo "== $1 -> $udid" >> "$LOG"
  [ -z "$udid" ] && return
  xcrun simctl boot "$udid" >> "$LOG" 2>&1
  xcrun simctl bootstatus "$udid" -b >> "$LOG" 2>&1
  xcrun simctl install "$udid" "$APP" >> "$LOG" 2>&1
  # Add Arqam as the first keyboard, then restart so the system picks it up.
  xcrun simctl spawn "$udid" defaults write -g AppleKeyboards -array \
    "$KEYBOARD" "en_US@sw=QWERTY;hw=Automatic" "ar@sw=Arabic;hw=Automatic" >> "$LOG" 2>&1
  xcrun simctl spawn "$udid" defaults write -g AppleKeyboardsExpanded -int 1 >> "$LOG" 2>&1
  xcrun simctl spawn "$udid" defaults write com.apple.Preferences KeyboardLastUsed -string "$KEYBOARD" >> "$LOG" 2>&1
  xcrun simctl shutdown "$udid" >> "$LOG" 2>&1
  xcrun simctl boot "$udid" >> "$LOG" 2>&1
  xcrun simctl bootstatus "$udid" -b >> "$LOG" 2>&1
  xcrun simctl spawn "$udid" defaults read -g AppleKeyboards >> "$LOG" 2>&1
  xcrun simctl ui "$udid" appearance dark >> "$LOG" 2>&1
  xcrun simctl status_bar "$udid" override --time "9:41" --dataNetwork wifi --wifiMode active \
    --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100 >> "$LOG" 2>&1

  local listing=(home type themes numbers languages sounds fonts)
  shoot "$udid" "$OUT/$2/en" en "${listing[@]}"
  shoot "$udid" "$OUT/$2/ar" ar "${listing[@]}"
  if [ "$3" = full ]; then
    local packs=(plus patterns heritage glow elegance colours gradients botanical tech sport sounds fonts)
    shoot "$udid" "$OUT/purchases" en "${packs[@]/#/buy-}"
  fi
  xcrun simctl shutdown "$udid" >> "$LOG" 2>&1
}

run_device "iPhone 17 Pro Max" iphone full
run_device "iPad Pro 13-inch" ipad short
xcrun simctl list devices available > "$OUT/devices.txt"
