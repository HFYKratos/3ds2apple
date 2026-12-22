#!/usr/bin/env bash
# run.sh — compile and run the pure 2-axis motion tilt tests with swiftc.
#
# Pure Swift (Foundation), no UIKit/CoreMotion/Combine: it compiles
# MotionTilt.swift and InputState.swift (with the LocalPlay L10n stub, unused
# here, and test-only ZK_BUTTON_* constants) plus this test folder. Intended for
# the macOS build VM.
#
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$DIR/../../../.." && pwd)"
SOURCES="$ROOT/ios/app/Sources"
STUB="$ROOT/ios/app/Tests/LocalPlayTests/L10nStub.swift"
OUT="${TMPDIR:-/tmp}/3ds2apple-motion-tilt-tests"
mkdir -p "$OUT"

echo "compiling motion tilt tests"
echo "  sources: MotionTilt.swift + InputState.swift + L10nStub"
echo "  tests:   $DIR"

swiftc -swift-version 5 -Onone -g -o "$OUT/motion-tilt-tests" \
    "$SOURCES/MotionTilt.swift" \
    "$SOURCES/InputState.swift" \
    "$STUB" \
    "$DIR"/*.swift
echo "running"
"$OUT/motion-tilt-tests"
