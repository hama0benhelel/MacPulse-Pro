#!/bin/bash
# Compile both targets, then ad hoc sign the nested bundle before its host.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
build="$PWD/build"
products="$build/Release"
app="$products/MacPulsePro.app"
widget="$app/Contents/PlugIns/MacPulseWidget.appex"
mkdir -p "$products"
xcodebuild -project MacPulsePro.xcodeproj -scheme MacPulsePro \
    -configuration Release -destination 'generic/platform=macOS' \
    -derivedDataPath "$build/DerivedData" -jobs 3 \
    ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
    CONFIGURATION_BUILD_DIR="$products" CODE_SIGNING_ALLOWED=NO "$@" build
entitlements="$(mktemp -d "${TMPDIR:-/tmp}/macpulse-entitlements.XXXXXXXX")"
trap 'unlink "$entitlements/app.plist" 2>/dev/null || true; unlink "$entitlements/widget.plist" 2>/dev/null || true; rmdir "$entitlements"' EXIT
group="$(/usr/libexec/PlistBuddy -c 'Print :MacPulseAppGroup' "$app/Contents/Info.plist")"
widget_group="$(/usr/libexec/PlistBuddy -c 'Print :MacPulseAppGroup' "$widget/Contents/Info.plist")"
[[ "$group" == "$widget_group" && "$group" =~ ^[a-zA-Z0-9.-]+$ ]]
sed "s/\$(MACPULSE_APP_GROUP)/$group/g" Resources/App.entitlements > "$entitlements/app.plist"
sed "s/\$(MACPULSE_APP_GROUP)/$group/g" Resources/Widget.entitlements > "$entitlements/widget.plist"
codesign --force --sign - --options runtime --entitlements "$entitlements/widget.plist" "$widget"
codesign --force --sign - --options runtime --entitlements "$entitlements/app.plist" "$app"
codesign --verify --deep --strict --verbose=2 "$app"
printf '\n%s\n' "$app"
