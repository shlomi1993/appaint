#!/usr/bin/env bash
# Runs the whole xcodebuild test suite (core, app and UI tests) for CI and turns failures into
# GitHub annotations, since job logs need sign-in to read. Result bundle: build/Test.xcresult.
set -uo pipefail
cd "$(dirname "$0")/.."

mkdir -p build
rm -rf build/Test.xcresult
xcodebuild -project Appaint.xcodeproj -scheme Appaint -configuration Debug \
    -derivedDataPath build/DerivedData -resultBundlePath build/Test.xcresult test 2>&1 | tee build/xcodebuild.log
status=${PIPESTATUS[0]}
grep -E '^/.+:[0-9]+: error: ' build/xcodebuild.log | sort -u | head -40 \
    | sed -E 's#^([^:]+):([0-9]+): error: (.*)#::error file=\1,line=\2::\3#'
grep -E 'encountered an error|Testing failed|\*\* TEST' build/xcodebuild.log | sort -u | head -10 \
    | sed -E 's#^[[:space:]]*(.*)#::error::\1#'
exit "$status"
