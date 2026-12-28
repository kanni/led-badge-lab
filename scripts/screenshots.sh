#!/bin/bash
# Takes screenshots of a development build in the iOS simulator, into build/shots.
# Usage: scripts/screenshots.sh path/to/LEDFunctionLab.app <phone id> [<small phone id>] [<iPad id>]
# The app opens straight on one screen with fixed content, see App/Sources/Demo.swift.
set -uo pipefail
cd "$(dirname "$0")/.."

app="$1"; phone="$2"; small="${3:-}"; pad="${4:-}"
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
  sleep "${WAIT:-3}"
  xcrun simctl io "$device" screenshot "$out/$name.png" >/dev/null 2>&1 && echo "Took $name"
}

look() { # device appearance text-size
  xcrun simctl ui "$1" appearance "$2"
  xcrun simctl ui "$1" content_size "$3"
}

prepare "$phone"
look "$phone" light large
WAIT=7 shot "$phone" phone-home home
for screen in home3d adjust adjust3d advanced advanced3d layer scope output movement presets shapes designs designs-empty sending done denied still; do
  shot "$phone" "phone-$screen" "$screen"
done
shot "$phone" phone-landscape-home3d home3d -demoLandscape

look "$phone" dark large
for screen in home adjust3d scope designs presets3d; do
  shot "$phone" "phone-dark-$screen" "$screen"
done

look "$phone" light accessibility-large
for screen in home layer adjust3d; do
  shot "$phone" "phone-largetext-$screen" "$screen"
done
look "$phone" light large

if [ -n "$small" ]; then
  prepare "$small"
  look "$small" light large
  WAIT=7 shot "$small" small-home home
  shot "$small" small-home3d home3d
  shot "$small" small-layer layer
fi

if [ -n "$pad" ]; then
  prepare "$pad"
  look "$pad" light large
  WAIT=7 shot "$pad" ipad-home home
  shot "$pad" ipad-adjust3d adjust3d
  shot "$pad" ipad-landscape-scope scope -demoLandscape
  look "$pad" dark large
  shot "$pad" ipad-dark-designs designs
fi

ls -la "$out"
