#!/bin/bash
# Builds build/LEDFunctionLab-unsigned.ipa. Needs a Mac with Xcode and XcodeGen (brew install xcodegen).
set -euo pipefail
cd "$(dirname "$0")/.."

command -v xcodegen >/dev/null || { echo "XcodeGen is missing. Run: brew install xcodegen" >&2; exit 1; }

rm -rf build
mkdir -p build/Payload
xcodegen generate

# AltStore compares build numbers. Run numbers are scoped to each workflow.
if [[ ${GITHUB_ACTIONS:-} == true ]]; then
  lane=1
  [[ $GITHUB_REF == refs/heads/main ]] || lane=2
  set -- "CURRENT_PROJECT_VERSION=$GITHUB_RUN_NUMBER.$lane.$GITHUB_RUN_ATTEMPT"
else
  set --
fi

xcodebuild build -quiet \
  -project LEDFunctionLab.xcodeproj \
  -scheme LEDFunctionLab \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" "$@"

app="build/DerivedData/Build/Products/Release-iphoneos/LEDFunctionLab.app"
for file in LEDFunctionLab Info.plist Assets.car; do
  [ -e "$app/$file" ] || { echo "The built app is missing $file" >&2; exit 1; }
done
for set in App/Assets.xcassets/AppIcon-*.appiconset; do
  icon=$(basename "$set" .appiconset)
  for key in CFBundleIcons CFBundleIcons~ipad; do
    /usr/libexec/PlistBuddy -c "Print :$key:CFBundleAlternateIcons:$icon" "$app/Info.plist" >/dev/null \
      || { echo "The built app does not offer the icon $icon ($key)" >&2; exit 1; }
  done
done

cp -R "$app" build/Payload/
(cd build && zip -qry LEDFunctionLab-unsigned.ipa Payload)
rm -rf build/Payload
echo "Done: build/LEDFunctionLab-unsigned.ipa"
