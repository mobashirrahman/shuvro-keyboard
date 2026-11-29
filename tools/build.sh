#!/bin/bash
# SPDX-License-Identifier: MPL-2.0
# Builds build/Shuvro.app, which contains the keyboard.
#
#   tools/build.sh
#   SIGN_IDENTITY="Developer ID Application: …" tools/build.sh
set -euo pipefail
cd "$(dirname "$0")/.."

version=$(cat VERSION)
build=$(git rev-list --count HEAD 2>/dev/null || echo 1)
identity=${SIGN_IDENTITY:--}

cargo build --release --locked -p shuvro-engine
# SwiftPM does not notice a new engine by itself.
touch app/Sources/CShuvro/empty.c
(cd app && swift build -c release)
products=$(cd app && swift build -c release --show-bin-path)
rm -f "$products/Shuvro" "$products/ShuvroKeyboard"
(cd app && swift build -c release)

out=build
app=$out/Shuvro.app
keyboard="$app/Contents/Resources/Shuvro Keyboard.app"
rm -rf "$app" "$out/icon"
mkdir -p "$app/Contents/MacOS" "$keyboard/Contents/MacOS" "$keyboard/Contents/Resources" "$out/icon"

xcrun actool app/Resources/AppIcon.icon --compile "$out/icon" --app-icon AppIcon \
    --output-partial-info-plist "$out/icon/partial.plist" --platform macosx \
    --minimum-deployment-target 27.0 --errors --warnings >/dev/null

bundle() { # bundle, executable, Info.plist
    cp "$products/$2" "$1/Contents/MacOS/$2"
    strip -x "$1/Contents/MacOS/$2"
    cp "$3" "$1/Contents/Info.plist"
    plutil -replace CFBundleShortVersionString -string "$version" "$1/Contents/Info.plist"
    plutil -replace CFBundleVersion -string "$build" "$1/Contents/Info.plist"
    plutil -lint -s "$1/Contents/Info.plist"
    cp "$out/icon/AppIcon.icns" "$out/icon/Assets.car" "$1/Contents/Resources/"
    {
        cat NOTICE.md
        for licence in LICENSES/MPL-2.0.txt LICENSES/MPL-1.1.txt LICENSES/third-party.txt; do
            printf '\n\n========== %s ==========\n\n' "$(basename "$licence" .txt)"
            cat "$licence"
        done
    } > "$1/Contents/Resources/Notices.txt"
}
bundle "$app" Shuvro app/Resources/Shuvro-Info.plist
bundle "$keyboard" ShuvroKeyboard app/Resources/Keyboard-Info.plist
cp app/Resources/MenuIcon.pdf "$keyboard/Contents/Resources/"

# Inner first: signing the app seals what it contains.
codesign --force --options runtime --timestamp=none --sign "$identity" "$keyboard"
codesign --force --options runtime --timestamp=none --sign "$identity" "$app"
codesign --verify --strict --deep "$app"
tools/check_bundle.sh "$app"
echo "Built $app $version ($build)"
