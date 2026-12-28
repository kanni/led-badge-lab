#!/bin/bash
# Builds build/LEDFunctionLab-unsigned.ipa. Needs a Mac with Xcode and XcodeGen (brew install xcodegen).
set -euo pipefail
cd "$(dirname "$0")/.."

command -v xcodegen >/dev/null || { echo "XcodeGen is missing. Run: brew install xcodegen" >&2; exit 1; }

rm -rf build
mkdir -p build/Payload
xcodegen generate

xcodebuild build \
  -project LEDFunctionLab.xcodeproj \
  -scheme LEDFunctionLab \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY=""

app="build/DerivedData/Build/Products/Release-iphoneos/LEDFunctionLab.app"
for file in LEDFunctionLab Info.plist index.html Assets.car; do
  [ -e "$app/$file" ] || { echo "The built app is missing $file" >&2; exit 1; }
done

cp -R "$app" build/Payload/
(cd build && zip -qry LEDFunctionLab-unsigned.ipa Payload)
rm -rf build/Payload
echo "Done: build/LEDFunctionLab-unsigned.ipa"
