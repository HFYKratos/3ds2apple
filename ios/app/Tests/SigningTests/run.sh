#!/usr/bin/env bash
# run.sh - host tests for v2 Signing core models (M0). Compile with swiftc on the macOS VM.
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$DIR/../../../.." && pwd)"
SOURCES="$ROOT/ios/app/Sources"
STUB="$ROOT/ios/app/Tests/LocalPlayTests/L10nStub.swift"
OUT="${TMPDIR:-/tmp}/3ds2apple-signing-tests"
mkdir -p "$OUT"
echo "compiling Signing M0 tests"
swiftc -swift-version 5 -Onone -g -o "$OUT/signing-tests" \
    "$SOURCES/Signing/OnDeviceSelfSign.swift" \
    "$SOURCES/Signing/SigningError.swift" \
    "$SOURCES/Signing/PortableProvenance.swift" \
    "$SOURCES/PortablePackage.swift" \
    "$SOURCES/PortablePackageArchive.swift" \
    "$SOURCES/GamePackInspection.swift" \
    "$STUB" \
    "$ROOT/ios/app/Tests/PortablePackageTests/Stubs.swift" \
    "$DIR/main.swift"
echo "running"
"$OUT/signing-tests"
