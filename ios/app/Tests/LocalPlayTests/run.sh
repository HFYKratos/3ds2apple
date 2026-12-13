#!/usr/bin/env bash
# run.sh — compile and run the Local Play model/message unit tests with swiftc.
#
# Pure Swift (Foundation only), no UIKit/Network/FFI, no simulator, no app
# target: it compiles the pure Local Play sources plus this test folder and runs
# the executable. The tests always use the local L10nStub.swift, never the
# app-only Localization.swift (that file depends on AppLog/Combine and is not
# part of the pure test set), so the same command works on the macOS build VM
# and on a Linux host.
#
#   bash ios/app/Tests/LocalPlayTests/run.sh
#   SWIFTC=/path/to/swiftc bash ios/app/Tests/LocalPlayTests/run.sh
#
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$DIR/../../../.." && pwd)"
SOURCES="$ROOT/ios/app/Sources"
OUT="${TMPDIR:-/tmp}/3ds2apple-local-play-tests"
mkdir -p "$OUT"

SWIFTC="${SWIFTC:-}"
if [[ -z "$SWIFTC" ]]; then
    if command -v swiftc >/dev/null 2>&1; then
        SWIFTC="$(command -v swiftc)"
    elif [[ -x /mnt/data/tmp/swift-toolchain/usr/bin/swiftc ]]; then
        SWIFTC=/mnt/data/tmp/swift-toolchain/usr/bin/swiftc
        export LD_LIBRARY_PATH="/mnt/data/tmp/swift-toolchain/libshim:/mnt/data/tmp/swift-toolchain/usr/lib/swift/linux${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    else
        echo "swiftc not found; set SWIFTC=/path/to/swiftc" >&2
        exit 2
    fi
fi

# Always the test stub: the real Localization.swift is app-only (AppLog/Combine)
# and would drag app sources into the pure Foundation test target.
LOC_SOURCE="$DIR/L10nStub.swift"

echo "compiling LocalPlay tests"
echo "  swiftc:  $SWIFTC"
echo "  sources: $SOURCES (LocalPlayModel, LocalPlayErrorMessage, ...) + $LOC_SOURCE"
echo "  tests:   $DIR"

"$SWIFTC" -swift-version 5 -Onone -g -o "$OUT/local-play-tests" \
    "$SOURCES/LocalPlayModel.swift" \
    "$SOURCES/LocalPlayErrorMessage.swift" \
    "$SOURCES/LocalPlayInterface.swift" \
    "$SOURCES/LocalPlayElection.swift" \
    "$SOURCES/LocalPlayDiscovery.swift" \
    "$LOC_SOURCE" \
    "$DIR/Main.swift" \
    "$DIR/TestSupport.swift" \
    "$DIR/LocalPlayTests.swift"
echo "running"
"$OUT/local-play-tests"
