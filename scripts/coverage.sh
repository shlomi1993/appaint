#!/usr/bin/env bash
# Runs the AppaintCore unit tests with coverage and prints the llvm-cov report.
# Usage: scripts/coverage.sh [--min PERCENT]   (fails when line coverage is below PERCENT)
set -euo pipefail
cd "$(dirname "$0")/../Packages/AppaintCore"

min=""
if [[ "${1:-}" == "--min" ]]; then min="$2"; fi

swift test --enable-code-coverage
codecov_json="$(swift test --show-codecov-path)"
profdata="$(dirname "$codecov_json")/default.profdata"
binary="$(swift build --show-bin-path)/AppaintCorePackageTests.xctest/Contents/MacOS/AppaintCorePackageTests"

report="$(xcrun llvm-cov report "$binary" -instr-profile "$profdata" -ignore-filename-regex '(Tests|\.build)/')"
echo "$report"

lines="$(echo "$report" | awk '/^TOTAL/ { print $10 }' | tr -d '%')"
echo "AppaintCore line coverage: ${lines}%"
if [[ -n "$min" ]] && awk -v l="$lines" -v m="$min" 'BEGIN { exit !(l < m) }'; then
    echo "error: line coverage ${lines}% is below ${min}%" >&2
    exit 1
fi
