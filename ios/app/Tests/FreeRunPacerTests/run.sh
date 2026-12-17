#!/usr/bin/env bash
# run.sh — compile and run the free-run pacer tests with swiftc.
#
# Pure Swift (Foundation only), no UIKit, no simulator, no app target.
# Intended for the macOS build VM.
#
#   bash ios/app/Tests/FreeRunPacerTests/run.sh
#
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$DIR/../../../.." && pwd)"
SOURCES="$ROOT/ios/app/Sources"
OUT="/tmp/3ds2apple-free-run-pacer-tests"
mkdir -p "$OUT"

echo "compiling free-run pacer tests"
echo "  sources: $SOURCES (FreeRunPacer.swift)"
echo "  tests:   $DIR"

swiftc -swift-version 5 -Onone -g -o "$OUT/free-run-pacer-tests" \
    "$SOURCES/FreeRunPacer.swift" \
    "$DIR"/*.swift
echo "running"
"$OUT/free-run-pacer-tests"
