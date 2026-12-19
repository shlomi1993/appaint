#!/usr/bin/env bash
# Captures light and dark screenshots of Appaint drawing its demo picture into docs/screenshots/.
# The app renders its own window (no Screen Recording permission needed) and quits.
#
# Usage: scripts/screenshots.sh [path/to/Appaint.app]
set -euo pipefail
cd "$(dirname "$0")/.."

app="${1:-}"
if [[ -z "$app" ]]; then
    xcodebuild -project Appaint.xcodeproj -scheme Appaint -configuration Debug \
        -derivedDataPath build/DerivedData build | grep -E "error:|\*\* BUILD" || true
    app="build/DerivedData/Build/Products/Debug/Appaint.app"
fi
bundle_id="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Contents/Info.plist")"
container_tmp="$HOME/Library/Containers/$bundle_id/Data/tmp"

mkdir -p docs/screenshots
for theme in light dark; do
    name="appaint-$theme"
    rm -f "$container_tmp/$name.png"
    # Launch through LaunchServices (a bare binary launch doesn't open a document window).
    open -W -n "$app" --args -AppaintDemo YES -AppaintSnapshot "$name" -theme "$theme" -ApplePersistenceIgnoreState YES
    if [[ -f "$container_tmp/$name.png" ]]; then
        cp "$container_tmp/$name.png" "docs/screenshots/$name.png"
        echo "Wrote docs/screenshots/$name.png"
    else
        echo "error: no snapshot for $theme" >&2
        exit 1
    fi
done
