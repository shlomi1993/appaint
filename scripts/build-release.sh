#!/usr/bin/env bash
# Builds a Release Appaint.app (universal arm64 + x86_64, ad hoc signed, hardened runtime)
# and packages it as dist/Appaint-<version>.zip, plus a DMG with --dmg.
#
# Usage: scripts/build-release.sh [--dmg]
set -euo pipefail
cd "$(dirname "$0")/.."

make_dmg=false
[[ "${1:-}" == "--dmg" ]] && make_dmg=true

# Regenerate the project when XcodeGen is installed; the committed project works without it.
if command -v xcodegen >/dev/null; then xcodegen generate --quiet; fi

derived=".dist/DerivedData"
xcodebuild -project Appaint.xcodeproj -scheme Appaint -configuration Release \
    -derivedDataPath "$derived" -destination "generic/platform=macOS" \
    ONLY_ACTIVE_ARCH=NO build | grep -E "error:|warning: |\*\* BUILD" || true

app="$derived/Build/Products/Release/Appaint.app"
[[ -d "$app" ]] || { echo "error: build failed, $app not found" >&2; exit 1; }

version="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist")"
echo "Architectures: $(lipo -archs "$app/Contents/MacOS/Appaint")"
codesign --verify --deep --strict "$app"
codesign -d --entitlements - "$app" 2>/dev/null | grep -q app-sandbox && echo "Signature OK, sandboxed"

mkdir -p dist
zip="dist/Appaint-$version.zip"
rm -f "$zip"
ditto -c -k --sequesterRsrc --keepParent "$app" "$zip"
echo "Wrote $zip ($(du -h "$zip" | cut -f1))"

if $make_dmg; then
    dmg="dist/Appaint-$version.dmg"
    staging="$(mktemp -d)"
    cp -R "$app" "$staging/"
    ln -s /Applications "$staging/Applications"
    rm -f "$dmg"
    hdiutil create -quiet -volname "Appaint $version" -srcfolder "$staging" -ov -format UDZO "$dmg"
    rm -rf "$staging"
    echo "Wrote $dmg"
fi
