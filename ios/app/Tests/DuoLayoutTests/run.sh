#!/usr/bin/env bash
# run.sh — compile and run the iPhone Duo layout engine tests with swiftc.
#
# Pure Swift (Foundation + CoreGraphics only), no UIKit, no simulator, no app
# target: it compiles DuoLayoutEngine.swift plus this test folder and runs the
# executable. Intended for the macOS build VM.
#
#   bash ios/app/Tests/DuoLayoutTests/run.sh
#
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$DIR/../../../.." && pwd)"
SOURCES="$ROOT/ios/app/Sources"
OUT="/tmp/3ds2apple-duo-layout-tests"
mkdir -p "$OUT"

echo "compiling Duo layout tests"
echo "  sources: $SOURCES (DuoLayoutEngine.swift)"
echo "  tests:   $DIR"

swiftc -swift-version 5 -Onone -g -o "$OUT/duo-layout-tests" \
    "$SOURCES/DuoLayoutEngine.swift" \
    "$DIR"/*.swift
echo "running"
"$OUT/duo-layout-tests"
