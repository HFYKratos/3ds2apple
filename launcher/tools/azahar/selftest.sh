#!/usr/bin/env bash
# selftest.sh — offline self-test for the Azahar round tools (no VM, no signing).
#
# Checks:
#   1. bash/python syntax
#   2. generic verifier reproduces VERIFY_OK True on existing 0073/0074 evidence
#   3. plan (preflight/T1) for 0074 does not touch the VM
#   4. optional synthetic MHXX-only fixture (--mhxx-fixture DIR --ref-ipa FILE):
#      pre-sign + full verify (unsigned assets/catalog/strings/GPL + signed nested checks)
#   5. negative test: an impossible marker must make the verifier fail
#
# Usage: selftest.sh [--skip-0073] [--skip-0074] [--skip-plan] \
#          [--mhxx-fixture DIR --ref-ipa FILE]
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
EVIDENCE_ROOT="${AZAHAR_EVIDENCE_ROOT:-/mnt/data/3ds2apple/verification-0.6.1/local-play/real-game/uds-trace}"
SKIP_0073=0; SKIP_0074=0; SKIP_PLAN=0; MHXX_DIR=""; REF_IPA=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --skip-0073) SKIP_0073=1; shift ;;
    --skip-0074) SKIP_0074=1; shift ;;
    --skip-plan) SKIP_PLAN=1; shift ;;
    --mhxx-fixture) MHXX_DIR="$2"; shift 2 ;;
    --ref-ipa) REF_IPA="$2"; shift 2 ;;
    -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
    *) echo "selftest: unknown option $1" >&2; exit 2 ;;
  esac
done
fail() { echo "SELFTEST FAIL: $*" >&2; exit 1; }

echo '== syntax'
bash -n "$DIR/azahar-round.sh" "$DIR/vm-round-stage.sh"
python3 -m py_compile "$DIR/verify_uds_ipa.py" "$DIR/render_evidence.py"
rm -rf "$DIR/__pycache__"
echo 'syntax OK'

if [[ "$SKIP_0073" == 0 && -d "$EVIDENCE_ROOT/build-5game-azahar-0073" ]]; then
  echo '== verifier regression: 0073 (5-game)'
  out=$(python3 "$DIR/verify_uds_ipa.py" --round 0073 --no-write 2>&1) || { echo "$out" | tail -20 >&2; fail '0073 verify'; }
  echo "$out" | grep -q 'VERIFY_OK True' || fail '0073 VERIFY_OK missing'
  echo '0073 VERIFY_OK True'
fi
if [[ "$SKIP_0074" == 0 && -d "$EVIDENCE_ROOT/build-5game-azahar-0074" ]]; then
  echo '== verifier regression: 0074 (5-game)'
  out=$(python3 "$DIR/verify_uds_ipa.py" --round 0074 --no-write 2>&1) || { echo "$out" | tail -20 >&2; fail '0074 verify'; }
  echo "$out" | grep -q 'VERIFY_OK True' || fail '0074 VERIFY_OK missing'
  echo '0074 VERIFY_OK True'
fi
if [[ "$SKIP_PLAN" == 0 && -f "$DIR/rounds/0074.json" ]]; then
  echo '== plan (preflight/T1, no VM)'
  out=$("$DIR/azahar-round.sh" plan --expect "$DIR/rounds/0074.json" --task-dir /tmp/azahar-selftest-plan 2>&1) || { echo "$out" >&2; fail 'plan 0074'; }
  echo "$out" | grep -q 'PLAN_OK' || fail 'PLAN_OK missing'
  echo 'plan PLAN_OK (no VM touched)'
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