#!/bin/bash
# Takes screenshots of a development build in the iOS simulator, into build/shots.
# Usage: scripts/screenshots.sh path/to/LEDFunctionLab.app <iPhone simulator id> [<iPad simulator id>]
# The app opens straight on one screen with fixed content, see App/Sources/Demo.swift.
set -uo pipefail
cd "$(dirname "$0")/.."

app="$1"; phone="$2"; pad="${3:-}"
bundle=com.example.ledfunctionlab
out=build/shots
mkdir -p "$out"

prepare() { # device
  xcrun simctl bootstatus "$1" -b >/dev/null 2>&1 # Starts it if needed, and waits until it is ready.
  xcrun simctl status_bar "$1" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 >/dev/null 2>&1 || true
  xcrun simctl install "$1" "$app"
}

shot() { # device name screen [more launch arguments]
  local device="$1" name="$2" screen="$3"; shift 3
  xcrun simctl terminate "$device" "$bundle" >/dev/null 2>&1 || true
  xcrun simctl launch "$device" "$bundle" -demo "$screen" "$@" >/dev/null || { echo "Could not open $name"; return; }
  sleep "${WAIT:-5}"
  xcrun simctl io "$device" screenshot "$out/$name.png" >/dev/null 2>&1 && echo "Took $name"
}

look() { # device appearance text-size
  xcrun simctl ui "$1" appearance "$2"
  xcrun simctl ui "$1" content_size "$3"
}

prepare "$phone"
look "$phone" light large
WAIT=8 shot "$phone" phone-home home
for screen in home3d adjust adjust3d advanced advanced3d layer scope output movement presets shapes designs designs-empty settings sending done denied still text textTwo adjustText fonts presetsText red green blue purple white; do
  shot "$phone" "phone-$screen" "$screen"
done
shot "$phone" phone-landscape-home3d home3d -demoLandscape
shot "$phone" phone-landscape-home home -demoLandscape

look "$phone" dark large
for screen in home adjust3d scope designs settings presets3d; do
  shot "$phone" "phone-dark-$screen" "$screen"
done

look "$phone" light accessibility-large
for screen in home layer adjust3d settings; do
  shot "$phone" "phone-largetext-$screen" "$screen"
done
look "$phone" light large

if [ -n "$pad" ]; then
  xcrun simctl shutdown "$phone" >/dev/null 2>&1 || true # One simulator at a time is all a small machine can carry.
  prepare "$pad"
  look "$pad" light large
  WAIT=8 shot "$pad" ipad-home home
  shot "$pad" ipad-adjust3d adjust3d
  shot "$pad" ipad-settings settings
  shot "$pad" ipad-landscape-scope scope -demoLandscape
  look "$pad" dark large
  shot "$pad" ipad-dark-designs designs
  look "$pad" light large
fi

ls "$out" | wc -l
