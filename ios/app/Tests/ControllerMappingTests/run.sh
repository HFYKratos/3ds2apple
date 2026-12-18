#!/usr/bin/env bash
# run.sh — compile and run the pure controller face-layout tests with swiftc.
#
# Pure Swift (Foundation), no UIKit/GameController/Combine: it compiles
# ControllerFaceLayout.swift with the LocalPlay L10n stub and this test folder.
# Intended for the macOS build VM.
#
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$DIR/../../../.." && pwd)"
SOURCES="$ROOT/ios/app/Sources"
STUB="$ROOT/ios/app/Tests/LocalPlayTests/L10nStub.swift"
OUT="${TMPDIR:-/tmp}/3ds2apple-controller-mapping-tests"
mkdir -p "$OUT"

echo "compiling controller mapping tests"
echo "  sources: ControllerFaceLayout.swift + L10nStub"
echo "  tests:   $DIR"

swiftc -swift-version 5 -Onone -g -o "$OUT/controller-mapping-tests" \
    "$SOURCES/ControllerFaceLayout.swift" \
    "$STUB" \
    "$DIR"/*.swift
echo "running"
"$OUT/controller-mapping-tests"
