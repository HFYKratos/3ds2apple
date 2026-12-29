#!/usr/bin/env bash
# vm-round-stage.sh — runs ON the macOS build VM (scp'd there by azahar-round.sh).
#
# Does: clean reset Zakuro build tree -> sync ~/task35/R to the base commit ->
# strict static lib build -> diag app build -> inject selected assets (mhxx or 5game)
#
# Post-consolidation (2026-12-16): round == patch group number; 0015+ means
# TOTAL=15 for round 0015 (0001-0009 + 0010-0015 six feature groups); strict log
# must read "[patches] 15 applied, 0 already applied, 0 failed".
# + GPL texts + Info fix -> package unsigned IPA.
#
# Prints machine-readable "KV key=value" lines consumed by azahar-round.sh.
# Fails hard (exit 1) on any strict-apply, patch, plist, asset, package or hash mismatch.
# --bundle-id defaults to com.kratos.3ds2apple; the approved 0.6.7 suffix round
# (com.kratos.3ds2apple.Y9G6H5HXCS) temporarily rewrites PROJECT_BUNDLE_IDENTIFIER
# in ios/app/project.yml before the XcodeGen build and restores it afterwards.
set -euo pipefail

ROUND=""
BASE=""
TOTAL=""
PATCH_SHA=""
PATCH_AFTER_PREFIX=""
LABEL=""
TASK_DIR=""
OUT_DIR=""
IPA_NAME=""
CATALOG_FILE=""
PAYLOAD_TITLES=""
BUNDLE_ID="com.kratos.3ds2apple"
ASSETS_ROOT="$HOME/task65-assets"
R_DIR="$HOME/task35/R"
ZAKURO_DIR="$HOME/vm-build/zakuro-0029"
MOLTENVK_DIR="$HOME/vm-build-assets/MoltenVK.framework"

usage() {
  cat <<'EOF'
Usage (on macOS VM, invoked by azahar-round.sh):
  bash ~/task<round>/vm-round-stage.sh --round 0015 --base COMMIT --version 0.6.1 --total 15 \
    --patch-sha SHA --patch-after-prefix c246296 --label mhxx --task-dir DIR \
    --out-dir DIR --ipa-name NAME --catalog-file PATH --payload-titles T1[,T2...] \
    [--bundle-id com.kratos.3ds2apple[(.Y9G6H5HXCS)]]
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --round) ROUND="$2"; shift 2 ;;
    --base) BASE="$2"; shift 2 ;;
    --version) VERSION="$2"; shift 2 ;;
    --total) TOTAL="$2"; shift 2 ;;
    --patch-sha) PATCH_SHA="$2"; shift 2 ;;
    --patch-after-prefix) PATCH_AFTER_PREFIX="$2"; shift 2 ;;
    --label) LABEL="$2"; shift 2 ;;
    --task-dir) TASK_DIR="$2"; shift 2 ;;
    --out-dir) OUT_DIR="$2"; shift 2 ;;
    --ipa-name) IPA_NAME="$2"; shift 2 ;;
    --catalog-file) CATALOG_FILE="$2"; shift 2 ;;
    --payload-titles) PAYLOAD_TITLES="$2"; shift 2 ;;
    --bundle-id) BUNDLE_ID="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "vm-round-stage: unknown argument: $1" >&2; exit 2 ;;
  esac
done

[[ -n "${VERSION:-}" ]] || VERSION="0.6.1"
case "$BUNDLE_ID" in
  com.kratos.3ds2apple|com.kratos.3ds2apple.Y9G6H5HXCS) ;;
  *) echo "vm-round-stage: unsupported --bundle-id: $BUNDLE_ID" >&2; exit 2 ;;
esac
BUNDLE_OVERRIDE=0
if [[ "$BUNDLE_ID" != "com.kratos.3ds2apple" ]]; then BUNDLE_OVERRIDE=1; fi
fail() { echo "VM_STAGE_FAIL: $*" >&2; exit 1; }
kv() { echo "KV $1=$2"; }
STEP="init"
step() { STEP="$1"; echo "== [vm-stage] $STEP =="; }
trap 'rc=$?; echo "VM_STAGE_FAIL: step=$STEP exit=$rc" >&2; exit $rc' ERR

for v in ROUND BASE TOTAL LABEL TASK_DIR OUT_DIR IPA_NAME CATALOG_FILE PAYLOAD_TITLES; do
  [[ -n "${!v}" ]] || fail "missing required option: $v"
done
[[ -d "$R_DIR/.git" ]] || fail "R repo missing: $R_DIR"
[[ -d "$ZAKURO_DIR/.git" ]] || fail "Zakuro build tree missing: $ZAKURO_DIR"
[[ -d "$ASSETS_ROOT/Frameworks" && -d "$ASSETS_ROOT/Covers" ]] || fail "task-65 assets missing: $ASSETS_ROOT"
[[ -f "$MOLTENVK_DIR/MoltenVK" ]] || fail "MoltenVK framework missing: $MOLTENVK_DIR"
[[ -f "$CATALOG_FILE" ]] || fail "catalog file missing: $CATALOG_FILE"
mkdir -p "$TASK_DIR" "$OUT_DIR"

export PATH="$HOME/xcodegen-dist/xcodegen/bin:$HOME/.cargo/bin:$PATH"
START_TS=$(date +%s)
kv ROUND "$ROUND"
kv BASE "$BASE"
kv MODE "$LABEL"
kv BUNDLE_ID "$BUNDLE_ID"

# ---------------------------------------------------------------- 1. clean reset
step clean-reset-zakuro
cd "$ZAKURO_DIR"
git reset --hard -q HEAD
git clean -fdq
[[ -z "$(git status --porcelain)" ]] || fail "Zakuro tree not clean after reset"
kv ZAKURO_HEAD "$(git log --oneline -1 | cut -d' ' -f1)"

# ---------------------------------------------------------------- 2. sync R
step sync-R
cd "$R_DIR"
git fetch -q "$HOME/ldn$ROUND.bundle" "refs/heads/ldn$ROUND-sync:refs/heads/ldn$ROUND-sync"
git checkout -f -q --detach "$BASE"
[[ "$(git rev-parse HEAD)" == "$BASE" ]] || fail "R HEAD != $BASE"
R_HEAD=$(git rev-parse HEAD)
kv R_HEAD "$R_HEAD"
ROUND_NUM="${ROUND%%-*}"
[[ "$ROUND_NUM" =~ ^[0-9]{4}$ ]] || fail "round must start with a 4-digit patch group: $ROUND"
PATCH_FILE=$(ls ios/zakuro-ios/patches/$ROUND_NUM-*.patch 2>/dev/null | head -1 || true)
[[ -n "$PATCH_FILE" && -f "$PATCH_FILE" ]] || fail "patch for group $ROUND_NUM not found in R"
PATCH_SHA_ACTUAL=$(shasum -a 256 "$PATCH_FILE" | awk '{print $1}')
[[ "$PATCH_SHA_ACTUAL" == "$PATCH_SHA" ]] || fail "patch sha mismatch: $PATCH_SHA_ACTUAL != $PATCH_SHA"
kv PATCH_FILE "$PATCH_FILE"
kv PATCH_SHA "$PATCH_SHA_ACTUAL"
ROW=$((10#$ROUND_NUM))
# 0.6.6+ GROUPS.md lists new groups as bullet rows ("- **0015-cheats.patch**：...");
# 0010-0013 use the 5-column mapping table. Accept either form (same as azahar-round.sh).
if ! grep -Eq "^\| $ROW \| $ROUND_NUM-" ios/zakuro-ios/patches/GROUPS.md \
   && ! grep -Eq "^- \*\*$ROUND_NUM-.*\.patch\*\*" ios/zakuro-ios/patches/GROUPS.md; then
  fail "GROUPS row $ROW missing (table or bullet row)"
fi
kv GROUPS_ROW "$ROW"
PATCH_COUNT=$(ls ios/zakuro-ios/patches/*.patch | wc -l | tr -d ' ')
[[ "$PATCH_COUNT" == "$TOTAL" ]] || fail "patch count $PATCH_COUNT != expected $TOTAL"
kv PATCH_COUNT "$PATCH_COUNT"

# ---------------------------------------------------------------- 3. static lib
step build-static-lib
cd "$R_DIR"
LIB_START=$(date +%s)
set +e
ZAKURO_STRICT_PATCHES=1 ZAKURO_DIR="$ZAKURO_DIR" bash scripts/build-zakuro-ios.sh > "$TASK_DIR/$ROUND-zakuro-build.log" 2>&1
LIB_RC=$?
set -e
LIB_ELAPSED=$(( $(date +%s) - LIB_START ))
if [[ "$LIB_RC" -ne 0 ]]; then
  tail -40 "$TASK_DIR/$ROUND-zakuro-build.log" >&2 || true
  fail "build-zakuro-ios.sh failed (exit $LIB_RC)"
fi
STRICT_LINE=$(grep -E '^\[patches\] [0-9]+ applied, [0-9]+ already applied, [0-9]+ failed$' "$TASK_DIR/$ROUND-zakuro-build.log" | tail -1 || true)
[[ "$STRICT_LINE" == "[patches] $TOTAL applied, 0 already applied, 0 failed" ]] || fail "strict summary mismatch: '$STRICT_LINE' (expected '$TOTAL applied, 0 already applied, 0 failed')"
APPLIED_LINES=$(grep -c '^\[patches\] applied:' "$TASK_DIR/$ROUND-zakuro-build.log" || true)
[[ "$APPLIED_LINES" == "$TOTAL" ]] || fail "applied lines $APPLIED_LINES != $TOTAL"
kv STRICT_LINE "$STRICT_LINE"
kv APPLIED_LINES "$APPLIED_LINES"
kv LIB_ELAPSED_S "$LIB_ELAPSED"
if [[ -n "$PATCH_AFTER_PREFIX" && "$PATCH_AFTER_PREFIX" != "none" ]]; then
  UDS_BLOB=$(git -C "$ZAKURO_DIR" hash-object crates/zakuro-core/src/services/uds.rs)
  case "$UDS_BLOB" in
    "$PATCH_AFTER_PREFIX"*) kv UDS_BLOB "$UDS_BLOB" ;;
    *) fail "uds.rs blob $UDS_BLOB does not start with patch after-prefix $PATCH_AFTER_PREFIX" ;;
  esac
fi
[[ -f "$R_DIR/build/ios/libzakuro_ios.a" ]] || fail "static lib missing"
LIB_BYTES=$(stat -f%z "$R_DIR/build/ios/libzakuro_ios.a")
LIB_SHA=$(shasum -a 256 "$R_DIR/build/ios/libzakuro_ios.a" | awk '{print $1}')
kv LIB_BYTES "$LIB_BYTES"
kv LIB_SHA256 "$LIB_SHA"

# ---------------------------------------------------------------- 4. diag app
step build-diag-app
cd "$R_DIR"
DIAG_START=$(date +%s)
if [[ "$BUNDLE_OVERRIDE" == 1 ]]; then
  python3 - "$R_DIR/ios/app/project.yml" "$BUNDLE_ID" <<'PY'
import sys
p, bid = sys.argv[1], sys.argv[2]
s = open(p, encoding='utf-8').read()
old = 'PRODUCT_BUNDLE_IDENTIFIER: "com.kratos.3ds2apple"'
new = 'PRODUCT_BUNDLE_IDENTIFIER: "%s"' % bid
if s.count(old) != 1:
    sys.stderr.write('bundle override: expected exactly 1 default PRODUCT_BUNDLE_IDENTIFIER line, got %d\n' % s.count(old))
    sys.exit(1)
open(p, 'w', encoding='utf-8').write(s.replace(old, new))
PY
  grep -q "PRODUCT_BUNDLE_IDENTIFIER: \"$BUNDLE_ID\"" "$R_DIR/ios/app/project.yml" || fail "project.yml bundle override not applied"
  PROJECT_YML_OVERRIDE=1
  # Restore on any exit path (build failure, ssh drop, kill) so a later default
  # build can never inherit the suffix bundle identifier.
  trap 'if [[ "${PROJECT_YML_OVERRIDE:-0}" == 1 ]]; then git -C "$R_DIR" checkout -q -- ios/app/project.yml 2>/dev/null || true; fi' EXIT
  kv PROJECT_YML_BUNDLE_OVERRIDE "$BUNDLE_ID"
fi
set +e
bash scripts/build-ios-app.sh --diag-local-play --keep-project > "$TASK_DIR/$ROUND-diag-build.log" 2>&1
DIAG_RC=$?
set -e
DIAG_ELAPSED=$(( $(date +%s) - DIAG_START ))
if [[ "$BUNDLE_OVERRIDE" == 1 ]]; then
  git -C "$R_DIR" checkout -q -- ios/app/project.yml
  [[ -z "$(git -C "$R_DIR" status --porcelain -- ios/app/project.yml)" ]] || fail "project.yml not restored after bundle override"
  PROJECT_YML_OVERRIDE=0
  kv PROJECT_YML_RESTORED 1
fi
if [[ "$DIAG_RC" -ne 0 ]]; then
  tail -40 "$TASK_DIR/$ROUND-diag-build.log" >&2 || true
  fail "build-ios-app.sh failed (exit $DIAG_RC)"
fi
grep -q '\[build-ios-app\] xcodebuild: ok' "$TASK_DIR/$ROUND-diag-build.log" || fail "diag app xcodebuild not ok"
SRC_APP="$R_DIR/ios/app/build/Release-iphoneos/3ds2apple.app"
[[ -d "$SRC_APP" ]] || fail "built app missing: $SRC_APP"
kv DIAG_ELAPSED_S "$DIAG_ELAPSED"

# ---------------------------------------------------------------- 5. inject assets
step inject-assets
APP="$TASK_DIR/app/3ds2apple.app"
rm -rf "$TASK_DIR/app"
mkdir -p "$TASK_DIR/app"
cp -R "$SRC_APP" "$APP"
mkdir -p "$APP/Frameworks" "$APP/Covers"
IFS=',' read -r -a TITLE_ARR <<< "$PAYLOAD_TITLES"
[[ "${#TITLE_ARR[@]}" -gt 0 ]] || fail "empty payload titles"
for tid in "${TITLE_ARR[@]}"; do
  [[ -f "$ASSETS_ROOT/Frameworks/GamePack-$tid.dylib" ]] || fail "missing pack asset for $tid"
  [[ -f "$ASSETS_ROOT/Covers/$tid.png" ]] || fail "missing cover asset for $tid"
  cp "$ASSETS_ROOT/Frameworks/GamePack-$tid.dylib" "$APP/Frameworks/GamePack-$tid.dylib"
  cp "$ASSETS_ROOT/Covers/$tid.png" "$APP/Covers/$tid.png"
done
cp "$CATALOG_FILE" "$APP/GameCatalog.json"
for f in LICENSE NOTICE THIRD_PARTY.md THIRD_PARTY_LICENSES.md; do
  cp "$R_DIR/$f" "$APP/$f"
done
cp -R "$R_DIR/licenses" "$APP/licenses"
# Diagnostic build injects an extra P2P Bonjour service at index 1; keep LDN only.
if /usr/libexec/PlistBuddy -c "Print :NSBonjourServices:1" "$APP/Info.plist" >/dev/null 2>&1; then
  /usr/libexec/PlistBuddy -c "Delete :NSBonjourServices:1" "$APP/Info.plist"
fi
python3 - "$APP/Info.plist" "$CATALOG_FILE" "$PAYLOAD_TITLES" "$VERSION" "$BUNDLE_ID" <<'PY'
import plistlib, json, sys
info = plistlib.load(open(sys.argv[1], 'rb'))
cat = json.load(open(sys.argv[2], encoding='utf-8'))
want = sys.argv[3].split(',')
errs = []
if info.get('CFBundleIdentifier') != sys.argv[5]: errs.append('bundle id %r != %r' % (info.get('CFBundleIdentifier'), sys.argv[5]))
if info.get('CFBundleShortVersionString') != sys.argv[4]: errs.append('version')
if info.get('CFBundleVersion') != '1': errs.append('build')
if info.get('ThreeDS2ApplePackageVersion') != sys.argv[4]: errs.append('package version')
if info.get('NSBonjourServices') != ['_3ds2apple-ldn._tcp']: errs.append('NSBonjourServices=%r' % (info.get('NSBonjourServices'),))
got = [g.get('titleID') for g in cat.get('games', [])]
if got != want: errs.append('catalog titles %r != %r' % (got, want))
if errs:
    sys.stderr.write('inject plist/catalog check failed: ' + ', '.join(errs) + chr(10))
    sys.exit(1)
PY
INJECTED_BYTES=$(du -sk "$APP" | awk '{print $1}')
kv INJECTED_TITLES "$PAYLOAD_TITLES"
kv INJECTED_APP_KB "$INJECTED_BYTES"

# ---------------------------------------------------------------- 6. package
step package-ipa
cd "$R_DIR"
PKG_START=$(date +%s)
set +e
MOLTENVK_FRAMEWORK="$MOLTENVK_DIR" bash scripts/package-ipa.sh "$APP" "$IPA_NAME" --out-dir "$OUT_DIR" --manifest "$OUT_DIR/manifest.json" --require-moltenvk > "$TASK_DIR/$ROUND-package.log" 2>&1
PKG_RC=$?
set -e
PKG_ELAPSED=$(( $(date +%s) - PKG_START ))
if [[ "$PKG_RC" -ne 0 ]]; then
  tail -40 "$TASK_DIR/$ROUND-package.log" >&2 || true
  fail "package-ipa.sh failed (exit $PKG_RC)"
fi
grep -q "CATALOG: games=${#TITLE_ARR[@]};" "$TASK_DIR/$ROUND-package.log" || fail "package log game count mismatch"
grep -q 'MOLTENVK: embedded (4822128 bytes)' "$TASK_DIR/$ROUND-package.log" || fail "MoltenVK not embedded per package log"
IPA_PATH="$OUT_DIR/$IPA_NAME.ipa"
[[ -f "$IPA_PATH" ]] || fail "unsigned IPA missing: $IPA_PATH"
UNSIGNED_BYTES=$(stat -f%z "$IPA_PATH")
UNSIGNED_SHA=$(shasum -a 256 "$IPA_PATH" | awk '{print $1}')
python3 - "$OUT_DIR/manifest.json" "$IPA_NAME.ipa" "$UNSIGNED_SHA" "$UNSIGNED_BYTES" "$VERSION" "$BUNDLE_ID" <<'PY'
import json, sys
m = json.load(open(sys.argv[1], encoding='utf-8'))
want_sha, want_bytes = sys.argv[3], int(sys.argv[4])
errs = []
if m.get('fileName') != sys.argv[2]: errs.append('fileName')
if m.get('sha256') != want_sha: errs.append('sha256')
if m.get('bytes') != want_bytes: errs.append('bytes')
if m.get('version') != sys.argv[5] or m.get('build') != 1 or m.get('bundleId') != sys.argv[6]: errs.append('identity')
if errs:
    sys.stderr.write('manifest check failed: ' + ', '.join(errs) + chr(10))
    sys.exit(1)
PY
kv PACKAGE_ELAPSED_S "$PKG_ELAPSED"
kv UNSIGNED_IPA "$IPA_PATH"
kv UNSIGNED_BYTES "$UNSIGNED_BYTES"
kv UNSIGNED_SHA256 "$UNSIGNED_SHA"
kv MANIFEST "$OUT_DIR/manifest.json"

# ---------------------------------------------------------------- 7. source hashes
step source-hashes
SH_FILE="$TASK_DIR/source-hashes.txt"
: > "$SH_FILE"
(
  cd "$ASSETS_ROOT"
  for tid in "${TITLE_ARR[@]}"; do
    shasum -a 256 "Frameworks/GamePack-$tid.dylib"
    shasum -a 256 "Covers/$tid.png"
  done
) >> "$SH_FILE"
(cd "$TASK_DIR" && shasum -a 256 "GameCatalog.json") >> "$SH_FILE"
kv SOURCE_HASHES "$SH_FILE"
kv TOTAL_ELAPSED_S "$(( $(date +%s) - START_TS ))"
kv STAGE DONE
echo "== [vm-stage] done in $(( $(date +%s) - START_TS ))s =="
