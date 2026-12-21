#!/usr/bin/env bash
# run.sh — compile and run the skin artwork unit tests with swiftc.
#
# Pure Swift (Foundation + CoreGraphics + CoreImage), no UIKit, no simulator, no
# app target: it compiles the iOS sources under ios/app/Sources/ControllerSkin plus
# the pure M4/M5 files (SkinArtworkGeometry, SkinScreenSupport), SkinScreenFilters
# (the readback CoreImage chain), ControlLayoutSupport, GameViewContentStage (the
# stage selector), and this test folder. Intended for the macOS build VM.
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$DIR/../../../.." && pwd)"
SOURCES="$ROOT/ios/app/Sources/ControllerSkin"
ARTWORK="$ROOT/ios/app/Sources/ControllerSkinArtwork"
OUT="/tmp/3ds2apple-skin-artwork-tests"
mkdir -p "$OUT"

echo "compiling skin artwork tests"
echo "  sources: $SOURCES + $ARTWORK/{SkinArtworkGeometry,SkinScreenSupport}.swift + SkinScreenFilters.swift + ControlLayoutSupport.swift + GameViewContentStage.swift"
echo "  tests:   $DIR"

swiftc -swift-version 5 -Onone -g -o "$OUT/skin-artwork-tests" \
    "$SOURCES"/*.swift \
    "$ARTWORK/SkinArtworkGeometry.swift" \
    "$ARTWORK/SkinScreenSupport.swift" \
    "$ROOT/ios/app/Sources/SkinScreenFilters.swift" \
    "$ROOT/ios/app/Sources/ControlLayoutSupport.swift" \
    "$ROOT/ios/app/Sources/GameViewContentStage.swift" \
    "$DIR"/*.swift
echo "running"
"$OUT/skin-artwork-tests"
