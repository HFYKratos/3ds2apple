#!/usr/bin/env bash
# run.sh — compile and run the pure ControlLayout tests with swiftc.
#
# Pure Swift (Foundation + CoreGraphics), no UIKit, no simulator, no app target.
# It compiles ControlLayout + AzaharControlDefaults + ControlLayoutSupport with
# the LocalPlay L10n stub and this test folder. Intended for the macOS build VM.
#
#   bash ios/app/Tests/ControlLayoutTests/run.sh
#
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$DIR/../../../.." && pwd)"
SOURCES="$ROOT/ios/app/Sources"
STUB="$ROOT/ios/app/Tests/LocalPlayTests/L10nStub.swift"
OUT="${TMPDIR:-/tmp}/3ds2apple-control-layout-tests"
mkdir -p "$OUT"

echo "compiling ControlLayout tests"
echo "  sources: ControlLayout.swift, AzaharControlDefaults.swift, ControlLayoutSupport.swift, GameViewGeometry.swift, ControlMarginLayout.swift, ControlEditGeometry.swift, GameViewContentStage.swift + L10nStub"
echo "  tests:   $DIR"

swiftc -swift-version 5 -Onone -g -o "$OUT/control-layout-tests" \
    "$SOURCES/ControlLayout.swift" \
    "$SOURCES/AzaharControlDefaults.swift" \
    "$SOURCES/ControlLayoutSupport.swift" \
    "$SOURCES/GameViewGeometry.swift" \
    "$SOURCES/ControlMarginLayout.swift" \
    "$SOURCES/ControlEditGeometry.swift" \
    "$SOURCES/GameViewContentStage.swift" \
    "$STUB" \
    "$DIR"/*.swift
echo "running"
"$OUT/control-layout-tests"
