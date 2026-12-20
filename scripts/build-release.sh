#!/usr/bin/env bash
# Builds a Release Appaint.app (universal arm64 + x86_64, ad hoc signed, hardened runtime)
# and packages it as dist/Appaint-<version>.zip, plus dist/Appaint.dmg with --dmg.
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
    # Drag-to-install disk image: the app next to an Applications link, with the app icon as
    # the volume icon. Unversioned so README can link to releases/latest/download/Appaint.dmg.
    dmg="dist/Appaint.dmg"
    work="$(mktemp -d)"
    trap 'rm -rf "$work"' EXIT
    mkdir "$work/staging"
    cp -R "$app" "$work/staging/"
    ln -s /Applications "$work/staging/Applications"
    cp "$app/Contents/Resources/AppIcon.icns" "$work/staging/.VolumeIcon.icns"
    hdiutil create -quiet -volname "Appaint $version" -srcfolder "$work/staging" -fs HFS+ -format UDRW -ov "$work/rw.dmg"
    if setfile="$(xcrun -f SetFile 2>/dev/null)"; then
        mount="$(hdiutil attach -nobrowse -noautoopen -readwrite "$work/rw.dmg" 2>/dev/null | awk -F'\t' '/\/Volumes\//{print $NF}')"
        "$setfile" -a C "$mount"
        hdiutil detach -quiet "$mount"
    fi
    rm -f "$dmg"
    hdiutil convert -quiet "$work/rw.dmg" -format UDZO -imagekey zlib-level=9 -o "$dmg"
    hdiutil verify -quiet "$dmg"
    echo "Wrote $dmg ($(du -h "$dmg" | cut -f1))"
fi
