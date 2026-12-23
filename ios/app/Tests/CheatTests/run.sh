#!/usr/bin/env bash
# run.sh — compile and run the pure cheat document/manager unit tests with swiftc.
#
# Pure Swift (Foundation only), no UIKit/Combine/simulator/app target: it
# compiles CheatManager.swift with the LocalPlay L10n stub, test stubs for
# StorageInspector/AtomicFileWriter/GameCatalog, and this test folder. The
# runtime FFI (zk_cheats_*) is exercised by the Rust/host tests and QA/A; this
# suite covers the app-side format, validation, editor model, limits and file
# authority that must match the runtime byte for byte.
#
#   bash ios/app/Tests/CheatTests/run.sh
#
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$DIR/../../../.." && pwd)"
STUB="$ROOT/ios/app/Tests/LocalPlayTests/L10nStub.swift"
OUT="${TMPDIR:-/tmp}/3ds2apple-cheat-tests"
mkdir -p "$OUT"

echo "compiling cheat document/manager tests"
echo "  sources: ios/app/Sources/CheatManager.swift + Tests/LocalPlayTests/L10nStub.swift"
echo "  tests:   $DIR"

swiftc -swift-version 5 -Onone -g -o "$OUT/cheat-tests" \
    "$ROOT/ios/app/Sources/CheatManager.swift" \
    "$STUB" \
    "$DIR"/*.swift
echo "running"
CHEAT_FIXTURES_DIR="$DIR/Fixtures" "$OUT/cheat-tests"
