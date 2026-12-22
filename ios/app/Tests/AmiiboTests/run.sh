#!/usr/bin/env bash
# run.sh — compile and run the Amiibo store/keys unit tests with swiftc.
#
# Pure Swift (Foundation only), no UIKit, no simulator, no app target: it
# compiles AmiiboStore.swift + AmiiboKeysStore.swift with the LocalPlay L10n
# stub and this test folder. Intended for the macOS build VM.
#
#   bash ios/app/Tests/AmiiboTests/run.sh
#
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$DIR/../../../.." && pwd)"
OUT="${TMPDIR:-/tmp}/3ds2apple-amiibo-tests"
mkdir -p "$OUT"

echo "compiling amiibo store tests"
echo "  sources: ios/app/Sources/AmiiboStore.swift + AmiiboKeysStore.swift + Tests/LocalPlayTests/L10nStub.swift"
echo "  tests:   $DIR"

swiftc -swift-version 5 -Onone -g -o "$OUT/amiibo-tests" \
    "$ROOT/ios/app/Sources/AmiiboStore.swift" \
    "$ROOT/ios/app/Sources/AmiiboKeysStore.swift" \
    "$ROOT/ios/app/Tests/LocalPlayTests/L10nStub.swift" \
    "$DIR"/*.swift
echo "running"
"$OUT/amiibo-tests"
