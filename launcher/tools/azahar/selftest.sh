#!/usr/bin/env bash
# selftest.sh — offline self-test for the Azahar round tools (no VM, no signing).
#
# Checks:
#   1. bash/python syntax
#   2. verifier regression on existing round evidence (if present; skipped with --skip-evidence)
#   3. plan (preflight/T1) for the current round expect (default 0015-067b1), no VM touched
#   4. PLUMESIGN resolution from a temporary git worktree (main-repo fallback,
#      explicit AZAHAR_PLUMESIGN override, invalid override rejected)
#   5. optional synthetic MHXX-only fixture (--mhxx-fixture DIR --ref-ipa FILE):
#      pre-sign + full verify + negative marker test
#
# online consolidation (0.6.3 13 groups; 0.6.4/0.6.5 same; 0.6.6 adds 0014-0015): round number ==
# current patch group number (current 0.6.7 fix-only expect 0015-067b1; groups 0014 motion + 0015 cheats;
# 0.6.6 expect 0015-066b1 is kept read-only as history).
# L4-2 expects 0015-0018-ui
# and pre-consolidation 0073-0080 are archived under rounds/archive/ and are not
# used by default. Defaults: evidence root is the current 0.6.7 trace
# (AZAHAR_EVIDENCE_ROOT override; 0.6.6/0.6.3 traces stay available via the env override),
# ref root for evidence regression is the 0.6.7 A-only new ref
# (verification-0.6.7/ref-0.6.3-067; --ref-root or AZAHAR_REF_ROOT override).
# T1 refs auto-match under
# /mnt/data/3ds2apple/toolchain/mac/t1-refs (AZAHAR_T1_REFS_ROOT override).
#
# Note: the worktree check runs the tools from a detached worktree at HEAD, so
# commit your changes before running selftest. No VM/device/signing is touched.
#
# Usage: selftest.sh [--round NNNN[-variant]] [--skip-plan] [--skip-evidence] \
#          [--ref-root DIR] [--mhxx-fixture DIR --ref-ipa FILE]
#   --round defaults to AZAHAR_SELFTEST_ROUND or 0015-067b1;
#   --ref-root defaults to AZAHAR_REF_ROOT or (for 0015-067b1) the A-only new ref root.
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
EVIDENCE_ROOT="${AZAHAR_EVIDENCE_ROOT:-/mnt/data/3ds2apple/verification-0.6.7/local-play/real-game/uds-trace}"
ROUND="${AZAHAR_SELFTEST_ROUND:-0015-067b1}"
REF_ROOT="${AZAHAR_REF_ROOT:-}"
SKIP_PLAN=0; SKIP_EVIDENCE=0; MHXX_DIR=""; REF_IPA=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --round) ROUND="$2"; shift 2 ;;
    --skip-plan) SKIP_PLAN=1; shift ;;
    --skip-evidence) SKIP_EVIDENCE=1; shift ;;
    --ref-root) REF_ROOT="$2"; shift 2 ;;
    --mhxx-fixture) MHXX_DIR="$2"; shift 2 ;;
    --ref-ipa) REF_IPA="$2"; shift 2 ;;
    -h|--help) sed -n '2,25p' "$0"; exit 0 ;;
    *) echo "selftest: unknown option $1" >&2; exit 2 ;;
  esac
done
EXPECT="$DIR/rounds/$ROUND.json"
[[ -f "$EXPECT" ]] || { echo "selftest: expect not found: $EXPECT" >&2; exit 2; }
if [[ -z "$REF_ROOT" && "$ROUND" == "0015-067b1" ]]; then
  REF_ROOT=/mnt/data/3ds2apple/verification-0.6.7/ref-0.6.3-067
fi
fail() { echo "SELFTEST FAIL: $*" >&2; exit 1; }

echo '== syntax'
bash -n "$DIR/azahar-round.sh" "$DIR/vm-round-stage.sh"
python3 -m py_compile "$DIR/verify_uds_ipa.py" "$DIR/render_evidence.py"
rm -rf "$DIR/__pycache__"
echo 'syntax OK'

if [[ "$SKIP_EVIDENCE" == 0 ]]; then
  echo "== verifier regression: round $ROUND evidence (if present)"
  found=0
  for d in "$EVIDENCE_ROOT/build-mhxx-azahar-$ROUND" "$EVIDENCE_ROOT/build-5game-azahar-$ROUND"; do
    if [[ -d "$d" ]]; then
      found=1
      REF_ARGS=()
      if [[ -n "$REF_ROOT" ]]; then
        REF_ARGS+=(--ref-root "$REF_ROOT")
        # 0.6.6 expect pins the removed 0.6.5 ref round 0013-065b1; when re-verifying the
        # 0.6.6 diag #4 evidence against the kept 0.6.3 ref, pass its directory round explicitly.
        [[ "$ROUND" == "0015-066b1" ]] && REF_ARGS+=(--ref-round 0013-063b1)
      fi
      out=$(python3 "$DIR/verify_uds_ipa.py" --round "$ROUND" --evidence-root "$EVIDENCE_ROOT" --no-write "${REF_ARGS[@]}" 2>&1) || { echo "$out" | tail -20 >&2; fail "$ROUND verify"; }
      echo "$out" | grep -q 'VERIFY_OK True' || fail "$ROUND VERIFY_OK missing"
      echo "$ROUND VERIFY_OK True (evidence_root=$EVIDENCE_ROOT ref_root=${REF_ROOT:-<default>})"
    fi
  done
  [[ "$found" == 1 ]] || echo "skip (no build-*-azahar-$ROUND evidence yet)"
fi

if [[ "$SKIP_PLAN" == 0 ]]; then
  echo '== plan (preflight/T1, no VM)'
  PLAN_REF_ARGS=()
  [[ -n "$REF_ROOT" ]] && PLAN_REF_ARGS+=(--ref-root "$REF_ROOT")
  out=$("$DIR/azahar-round.sh" plan --expect "$EXPECT" --task-dir /tmp/azahar-selftest-plan "${PLAN_REF_ARGS[@]}" 2>&1) || { echo "$out" >&2; fail "plan $ROUND"; }
  echo "$out" | grep -q 'PLAN_OK' || fail 'PLAN_OK missing'
  if echo "$out" | grep -q 'T1 reference verified'; then
    echo 'plan PLAN_OK + T1 reference verified (durable default; no VM touched)'
  else
    echo 'plan PLAN_OK (T1 reference unavailable; pass --t1-ref-dir for independent T1 check; no VM touched)'
  fi
fi
if [[ "$SKIP_PLAN" == 0 ]] && git -C "$DIR" rev-parse --show-toplevel >/dev/null 2>&1; then
  REPO_ROOT=$(git -C "$DIR" rev-parse --show-toplevel)
  TMP_BASE="${AZAHAR_TMP_ROOT:-/mnt/data/tmp}"
  WT_TMP="$(mktemp -d "$TMP_BASE/azahar-selftest-wt.XXXXXX")"
  WT="$WT_TMP/wt"
  FAKE_PS="$WT_TMP/fake-plumesign"
  BAD_PS="$WT_TMP/does-not-exist"
  cleanup_wt() {
    git -C "$REPO_ROOT" worktree remove --force "$WT" >/dev/null 2>&1 || true
    rm -rf "$WT_TMP" "$WT" 2>/dev/null || true
  }
  trap cleanup_wt EXIT
  echo '== PLUMESIGN resolution from a git worktree (main-repo fallback + AZAHAR_PLUMESIGN)'
  git -C "$REPO_ROOT" worktree add -q --detach "$WT" HEAD || fail 'temp worktree add failed'
  [[ ! -e "$WT/launcher/linux/vendor/plumesign-linux-x86_64" ]] || fail 'temp worktree unexpectedly has a vendored plumesign'
  out=$(cd "$WT" && "$WT/launcher/tools/azahar/azahar-round.sh" plan --expect "$EXPECT" --task-dir "$WT_TMP/plan" 2>&1) || { echo "$out" >&2; fail 'worktree plan with plumesign fallback'; }
  echo "$out" | grep -q 'PLAN_OK' || fail 'worktree PLAN_OK missing'
  ps_path=$(printf '%s\n' "$out" | sed -n 's/^\[azahar\] plumesign=\([^ ]*\).*/\1/p' | head -1)
  [[ -n "$ps_path" && -x "$ps_path" ]] || fail "worktree plan did not resolve an executable plumesign (got: $ps_path)"
  case "$ps_path" in */launcher/linux/vendor/plumesign-linux-x86_64) ;; *) fail "unexpected plumesign path: $ps_path" ;; esac
  echo "worktree fallback resolved plumesign: $ps_path"
  printf '#!/bin/sh\necho fake-plumesign\n' > "$FAKE_PS"; chmod +x "$FAKE_PS"
  out=$(cd "$WT" && AZAHAR_PLUMESIGN="$FAKE_PS" "$WT/launcher/tools/azahar/azahar-round.sh" plan --expect "$EXPECT" --task-dir "$WT_TMP/plan-fake" 2>&1) || { echo "$out" >&2; fail 'plan with explicit AZAHAR_PLUMESIGN'; }
  printf '%s\n' "$out" | grep -q "plumesign=$FAKE_PS" || fail 'explicit AZAHAR_PLUMESIGN override not used'
  echo 'explicit AZAHAR_PLUMESIGN override OK'
  if ( cd "$WT" && AZAHAR_PLUMESIGN="$BAD_PS" "$WT/launcher/tools/azahar/azahar-round.sh" plan --expect "$EXPECT" --task-dir "$WT_TMP/plan-bad" > "$WT_TMP/bad.log" 2>&1 ); then
    fail 'invalid AZAHAR_PLUMESIGN unexpectedly accepted'
  fi
  grep -q 'AZAHAR_PLUMESIGN is not executable' "$WT_TMP/bad.log" || fail 'invalid AZAHAR_PLUMESIGN error message missing'
  echo 'invalid AZAHAR_PLUMESIGN rejected'
  cleanup_wt
  trap - EXIT
fi
if [[ -n "$MHXX_DIR" ]]; then
  [[ -f "$MHXX_DIR/expect.json" ]] || fail "missing $MHXX_DIR/expect.json"
  ARGS=(--round 9999 --expect "$MHXX_DIR/expect.json" --evidence-dir "$MHXX_DIR" --no-write)
  [[ -n "$REF_IPA" ]] && ARGS+=(--ref-ipa "$REF_IPA")
  echo '== synthetic MHXX-only: pre-sign'
  out=$(python3 "$DIR/verify_uds_ipa.py" "${ARGS[@]}" --phase pre-sign 2>&1) || { echo "$out" | tail -20 >&2; fail 'MHXX pre-sign'; }
  echo "$out" | grep -q 'VERIFY_PRECHECK_OK True' || fail 'MHXX precheck'
  echo 'MHXX pre-sign OK'
  [[ -n "$REF_IPA" ]] || { echo 'MHXX full skipped (no --ref-ipa)'; exit 0; }
  echo '== synthetic MHXX-only: full (signed nested checks vs ref)'
  out=$(python3 "$DIR/verify_uds_ipa.py" "${ARGS[@]}" 2>&1) || { echo "$out" | tail -20 >&2; fail 'MHXX full'; }
  echo "$out" | grep -q 'VERIFY_OK True' || fail 'MHXX full VERIFY_OK'
  echo 'MHXX full VERIFY_OK True'
  echo '== negative test: impossible marker must fail'
  python3 - "$MHXX_DIR/expect.json" <<'PY'
import json, pathlib, sys
e = json.loads(pathlib.Path(sys.argv[1]).read_text())
e['markers']['new']['THIS_MARKER_MUST_NOT_EXIST'] = '>=1'
pathlib.Path('/tmp/azahar-selftest-bad-expect.json').write_text(json.dumps(e))
PY
  if python3 "$DIR/verify_uds_ipa.py" --round 9999 --expect /tmp/azahar-selftest-bad-expect.json --evidence-dir "$MHXX_DIR" --ref-ipa "$REF_IPA" --no-write >/tmp/azahar-selftest-neg.log 2>&1; then
    fail 'negative test unexpectedly passed'
  fi
  grep -q 'VERIFY_OK False' /tmp/azahar-selftest-neg.log || fail 'negative test did not report VERIFY_OK False'
  echo 'negative test failed as expected'
fi
echo 'SELFTEST OK'
