#!/usr/bin/env bash
# run.sh — compile and run the 0.7.0 PC-free parser/importer tests with swiftc.
#
# Pure Swift (Foundation + CryptoKit + Compression + Security), no UIKit, no
# simulator, no app target. Intended for the macOS build VM.
#
# Optional real-sample smoke (samples are NOT in git):
#   PCFREE_SMOKE_PACKAGE=/path/to/pack.32a \
#   PCFREE_SMOKE_DYLIB=/path/to/GamePack-signed.dylib \
#   PCFREE_SMOKE_TEAM=Y9G6H5HXCS \
#   PCFREE_SMOKE_EXPECT_CERT=90d9feb66bd3017a97fef28469bf23e62c636856f21803375d18c9aa83adc634 \
#   bash ios/app/Tests/PortablePackageTests/run.sh
#
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$DIR/../../../.." && pwd)"
SOURCES="$ROOT/ios/app/Sources"
STUB="$ROOT/ios/app/Tests/LocalPlayTests/L10nStub.swift"
OUT="${TMPDIR:-/tmp}/3ds2apple-portable-package-tests"
mkdir -p "$OUT"

echo "compiling portable package tests"
echo "  sources: PortablePackage.swift + PortablePackageArchive.swift + GamePackInspection.swift + L10nStub"
echo "  tests:   $DIR"

swiftc -swift-version 5 -Onone -g -o "$OUT/portable-package-tests" \
    "$SOURCES/PortablePackage.swift" \
    "$SOURCES/PortablePackageArchive.swift" \
    "$SOURCES/GamePackInspection.swift" \
    "$STUB" \
    "$DIR"/*.swift
echo "running"
"$OUT/portable-package-tests"
