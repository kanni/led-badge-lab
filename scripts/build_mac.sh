#!/bin/bash
# Builds build/LEDBadgeFlasher-mac.zip, the Mac app that flashes badge firmware.
# Needs a Mac with Xcode and XcodeGen (brew install xcodegen). With Rust (cargo) it also builds
# the flashing tool wchisp and puts it into the app. Without Rust the app needs an installed wchisp.
set -euo pipefail
cd "$(dirname "$0")/.."

WCHISP_VERSION=0.3.0
vendor=Mac/Vendor
logs=build/logs
dd=build/MacDerivedData
app="$dd/Build/Products/Release/LEDBadgeFlasher.app"
zip=build/LEDBadgeFlasher-mac.zip

command -v xcodegen >/dev/null || { echo "XcodeGen is missing. Run: brew install xcodegen" >&2; exit 1; }

# Only what this script makes is removed: build/ may also hold test logs and screenshots.
rm -rf "$app" "$zip" build/wchisp-*-source.crate
mkdir -p "$logs" "$vendor"

# Prints the end of a log, with long lines cut, so that a failure can be read in a CI log.
show_log() { echo "--- last lines of $1"; tail -n "${2:-40}" "$1" | cut -c1-900; echo "---"; }

# 1. The flashing tool, as Mac/Vendor/wchisp. A tool that is already there is kept.
build_tool() { # build_tool <rust target> <folder>: leaves <folder>/bin/wchisp
  local log="$logs/wchisp-$1.log"
  echo "Building wchisp $WCHISP_VERSION for $1 ..."
  if MACOSX_DEPLOYMENT_TARGET=11.0 cargo install wchisp --version "$WCHISP_VERSION" --locked \
       --root "$2" --target "$1" > "$log" 2>&1 && [ -x "$2/bin/wchisp" ]; then
    return 0
  fi
  echo "wchisp could not be built for $1."
  show_log "$log" 30
  return 1
}

if [ -f "$vendor/wchisp" ]; then
  echo "Using the wchisp that is already in $vendor."
elif ! command -v cargo >/dev/null; then
  echo "Rust (cargo) is missing, so the app is built without wchisp."
  echo "The app will then need an installed wchisp: cargo install wchisp, or one in /opt/homebrew/bin or /usr/local/bin."
else
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  case "$(uname -m)" in
    arm64) host=aarch64-apple-darwin; other=x86_64-apple-darwin ;;
    *)     host=x86_64-apple-darwin;  other=aarch64-apple-darwin ;;
  esac
  host_tool=""; other_tool=""
  if build_tool "$host" "$tmp/$host"; then host_tool="$tmp/$host/bin/wchisp"; fi
  installed=""
  if command -v rustup >/dev/null; then installed=$(rustup target list --installed 2>/dev/null || true); fi
  if grep -qx "$other" <<< "$installed"; then
    if build_tool "$other" "$tmp/$other"; then other_tool="$tmp/$other/bin/wchisp"; fi
  else
    echo "The Rust target $other is not installed (rustup target add $other), so wchisp is not built for it."
  fi
  if [ -n "$host_tool" ] && [ -n "$other_tool" ]; then
    lipo -create -output "$vendor/wchisp" "$host_tool" "$other_tool"
    echo "wchisp is universal: $(lipo -archs "$vendor/wchisp")."
  elif [ -n "$host_tool$other_tool" ]; then
    cp "$host_tool$other_tool" "$vendor/wchisp"
    echo "wchisp is built for one architecture only: $(lipo -archs "$vendor/wchisp")."
  else
    echo "wchisp could not be built. The app is built without it and will need an installed wchisp."
  fi
  if [ -f "$vendor/wchisp" ]; then
    chmod 755 "$vendor/wchisp"
    # The licence text and the source package of the tool, as cargo downloaded them.
    cargo_home="${CARGO_HOME:-$HOME/.cargo}"
    licence=$(ls "$cargo_home"/registry/src/*/wchisp-"$WCHISP_VERSION"/LICENSE* 2>/dev/null | head -n 1 || true)
    crate=$(ls "$cargo_home"/registry/cache/*/wchisp-"$WCHISP_VERSION".crate 2>/dev/null | head -n 1 || true)
    if [ -n "$licence" ]; then cp "$licence" "$vendor/wchisp-LICENSE.txt"; else echo "The licence text of wchisp was not found in $cargo_home/registry."; fi
    if [ -n "$crate" ]; then cp "$crate" "$vendor/wchisp-$WCHISP_VERSION.crate"; else echo "The source package of wchisp was not found in $cargo_home/registry."; fi
  fi
fi

# 2. The app. The project copies the tool, its licence and THIRD-PARTY.md into Contents/Resources
#    and signs everything ad hoc ("-"), so there is no certificate and no team.
(cd Mac && xcodegen generate)

build_app() { # build_app <log> <more settings for xcodebuild>
  local log="$1"; shift
  xcodebuild build -quiet \
    -project Mac/LEDBadgeFlasher.xcodeproj \
    -scheme LEDBadgeFlasher \
    -configuration Release \
    -destination 'generic/platform=macOS' \
    -derivedDataPath "$dd" \
    CODE_SIGN_IDENTITY=- \
    "$@" > "$log" 2>&1
}

echo "Building the app for arm64 and x86_64 ..."
if ! build_app "$logs/mac-build.log" ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO; then
  echo "The universal build failed."
  show_log "$logs/mac-build.log"
  grep -E "error:" "$logs/mac-build.log" | cut -c1-900 | head -n 40 || true
  host_arch=$(uname -m)
  echo "Building the app for $host_arch only ..."
  rm -rf "$app"
  if ! build_app "$logs/mac-build-$host_arch.log" ARCHS="$host_arch" ONLY_ACTIVE_ARCH=NO; then
    show_log "$logs/mac-build-$host_arch.log"
    grep -E "error:" "$logs/mac-build-$host_arch.log" | cut -c1-900 | head -n 40 || true
    echo "The app could not be built." >&2
    exit 1
  fi
fi

# 3. Checks.
for file in Contents/MacOS/LEDBadgeFlasher Contents/Info.plist Contents/Resources/Assets.car Contents/Resources/THIRD-PARTY.md; do
  [ -e "$app/$file" ] || { echo "The built app is missing $file" >&2; (ls -R "$app" | head -n 60 >&2) || true; exit 1; }
done
codesign --verify --deep --verbose=2 "$app" 2>&1 | cut -c1-900
echo "App: $(lipo -archs "$app/Contents/MacOS/LEDBadgeFlasher")"
tool="$app/Contents/Resources/wchisp"
if [ -f "$tool" ]; then
  [ -x "$tool" ] || { echo "The wchisp in the app is not executable" >&2; exit 1; }
  echo "wchisp in the app: $(lipo -archs "$tool")"
  codesign --verify --verbose=2 "$tool" 2>&1 | cut -c1-900
  "$tool" --version || echo "Warning: the wchisp in the app did not start on this Mac."
  [ -f "$app/Contents/Resources/wchisp-LICENSE.txt" ] || echo "Warning: the app carries wchisp without wchisp-LICENSE.txt."
  # The source package goes next to the zip, so that a release can offer it with the app.
  if [ -f "$vendor/wchisp-$WCHISP_VERSION.crate" ]; then
    cp "$vendor/wchisp-$WCHISP_VERSION.crate" "build/wchisp-$WCHISP_VERSION-source.crate"
  else
    echo "Warning: there is no wchisp source package to publish with the app."
  fi
else
  echo "wchisp in the app: none. The app will look for an installed wchisp."
fi

# 4. The zip. ditto keeps the signature and the executable bits.
ditto -c -k --keepParent "$app" "$zip"
ls -l "$zip" | cut -c1-200
echo "Done: $zip"
