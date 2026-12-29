#!/usr/bin/env bash
# azahar-round.sh — one-command build/sign/verify pipeline for 0.6.5 Azahar
# diag shells (MHXX-only by default; --mode 5game for the regular 5-game shell).
#
#   azahar-round.sh plan  --expect launcher/tools/azahar/rounds/0015-066b1.json
#   azahar-round.sh build --expect launcher/tools/azahar/rounds/0015-066b1.json --evidence-root DIR
#   azahar-round.sh build --round 0016 --new-markers "a|b" --gone-markers "c|d" --retain-from 0015-066b1
#   azahar-round.sh verify --round 0015-066b1 --no-write
#   azahar-round.sh plan  --round 0014 ...      # preflight only, no VM touched
#
# online consolidation (0.6.3 13 groups; 0.6.4/0.6.5 same 13; 0.6.6 adds 0014-0015 -> 15 groups): round number == current patch group
# number (0001-0013; 0010=uds-protocol, 0011=uds-auth-identity-services,
# 0012=azahar-localplay, 0013=hybrid-sidebar-swap; new features start at 0014;
# variant labels like 0015-066b1 use the leading 4 digits as group). L4-2 expects
# 0015-0018-ui and pre-consolidation 0073-0080 are archived under
# launcher/tools/azahar/rounds/archive/.
#
# Defaults target the current 0.6.7 fix-only round (0.6.6 released evidence stays retained; old verification-0.6.1
# paths are gone; 0.6.3 diag evidence stays under verification-0.6.3-beta1):
#   evidence root  versioned: 0.6.7 -> /mnt/data/3ds2apple/verification-0.6.7/local-play/real-game/uds-trace
#                  0.6.6 -> /mnt/data/3ds2apple/verification-0.6.6/local-play/real-game/uds-trace
#                  0.6.5 -> /mnt/data/3ds2apple/verification-0.6.5/local-play/real-game/uds-trace
#                  0.6.4 -> /mnt/data/3ds2apple/verification-0.6.4/local-play/real-game/uds-trace
#                  0.6.3 -> /mnt/data/3ds2apple/verification-0.6.3-beta1/local-play/real-game/uds-trace
#                  (future versions -> verification-<VERSION>/local-play/real-game/uds-trace)
#                  overrides: --evidence-root > AZAHAR_EVIDENCE_ROOT > versioned default
#   T1 ref root    /mnt/data/3ds2apple/toolchain/mac/t1-refs
#                  (current 0.6.7 round 0015-067b1 -> uds-0015-066-ref T1_15; 0.6.6 round 0015-066b1 T1_15 too)
#                  overrides: --t1-ref-dir > AZAHAR_T1_REFS_ROOT > auto-match by expected T1
#   ref root       reference signed IPAs for full verify (0.6.7 uses the A-only new ref)
#                  default for 0.6.7: /mnt/data/3ds2apple/verification-0.6.7/ref-0.6.3-067
#                  (other versions: evidence root); overrides: --ref-root > AZAHAR_REF_ROOT > versioned default
#
#   identity       bundle id defaults to the legacy com.kratos.3ds2apple. The
#                  0.6.7 suffix-bundle-id validation round (user-approved
#                  2026-12-29) overrides it to com.kratos.3ds2apple.Y9G6H5HXCS
#                  and application_identifier Y9G6H5HXCS.com.kratos.3ds2apple.Y9G6H5HXCS
#                  via --bundle-id / --application-identifier or AZAHAR_BUNDLE_ID /
#                  AZAHAR_APP_ID. Only those two exact identities are accepted;
#                  the override is recorded in the evidence expect.json only when
#                  active, so default/old rounds are unchanged.
#
# Pipeline (host orchestrator):
#   preflight -> boot/reuse macOS VM -> clean reset VM tree + strict static lib
#   -> diag app + selected assets/catalog + GPL + MoltenVK -> package unsigned IPA
#   -> scp -> plumesign sign -> pre-sign strings check -> full verify (generic
#   verify_uds_ipa.py) -> evidence README/manifests -> VM shutdown -> summary.
#
# Constraints: never touches phones; no tag/Release/upload; VM shutdown verified.
# Design: MHXX-only (mode mhxx) injects only title 0004000000197100; mode 5game
# injects all task-65 five-game assets. See launcher.md for full usage.
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel)"
VERIFY_PY="$SCRIPT_DIR/verify_uds_ipa.py"
VM_STAGE_SH="$SCRIPT_DIR/vm-round-stage.sh"
ROUNDS_DIR="$SCRIPT_DIR/rounds"
# Evidence root is resolved after VERSION is known: --evidence-root > AZAHAR_EVIDENCE_ROOT > versioned default.
EVIDENCE_ROOT="${AZAHAR_EVIDENCE_ROOT:-}"
TMP_ROOT="${AZAHAR_TMP_ROOT:-/mnt/data/tmp}"
T1_REFS_ROOT="${AZAHAR_T1_REFS_ROOT:-/mnt/data/3ds2apple/toolchain/mac/t1-refs}"
SSH_KEY="${AZAHAR_SSH_KEY:-$HOME/.ssh/3ds2apple_macos}"
VM_HOST="${AZAHAR_VM_HOST:-kratoshuakrat@127.0.0.1}"
VM_PORT="${AZAHAR_VM_PORT:-2222}"
# Main checkout root: explicit override, else derived from the git common dir
# (so a worktree run can still find the gitignored VM scripts, vendor binaries, etc.).
_COMMON_GIT_DIR="$(git -C "$REPO_ROOT" rev-parse --git-common-dir 2>/dev/null || true)"
if [[ -n "$_COMMON_GIT_DIR" ]]; then
  if [[ "$_COMMON_GIT_DIR" != /* ]]; then _COMMON_GIT_DIR="$REPO_ROOT/$_COMMON_GIT_DIR"; fi
  _MAIN_FROM_GIT="$(cd "$(dirname "$_COMMON_GIT_DIR")" && pwd)"
else
  _MAIN_FROM_GIT="$REPO_ROOT"
fi
MAIN_REPO_ROOT="${AZAHAR_MAIN_REPO:-$_MAIN_FROM_GIT}"
VM_ROOT="$REPO_ROOT"
if [[ ! -d "$VM_ROOT/macOS" && -d "$MAIN_REPO_ROOT/macOS" ]]; then VM_ROOT="$MAIN_REPO_ROOT"; fi
# plumesign resolution: explicit AZAHAR_PLUMESIGN > current repo > main repo.
# The Linux binary is gitignored, so a worktree only has it via the main checkout.
if [[ -n "${AZAHAR_PLUMESIGN:-}" ]]; then
  PLUMESIGN="$AZAHAR_PLUMESIGN"
else
  PLUMESIGN=""
  for _ps_cand in "$REPO_ROOT/launcher/linux/vendor/plumesign-linux-x86_64" "$MAIN_REPO_ROOT/launcher/linux/vendor/plumesign-linux-x86_64"; do
    if [[ -x "$_ps_cand" ]]; then PLUMESIGN="$_ps_cand"; break; fi
  done
  if [[ -z "$PLUMESIGN" ]]; then PLUMESIGN="$REPO_ROOT/launcher/linux/vendor/plumesign-linux-x86_64"; fi
fi
BOOT_SCRIPT="$VM_ROOT/macOS/scripts/boot-macos-tahoe.sh"
MONITOR_SOCK="$VM_ROOT/macOS/state/monitor.sock"
SERIAL_LOG="$VM_ROOT/macOS/logs/serial-tahoe-run.log"
MHXX_TITLE="0004000000197100"
ALL_TITLES="0004000000048100,0004000000073200,000400000017D500,0004000000197100,00040000001A8B00"

say()  { printf '[azahar] %s\n' "$*"; }
warn() { printf '[azahar] WARN: %s\n' "$*" >&2; }
die()  { printf '[azahar] ERROR: %s\n' "$*" >&2; exit 1; }

# Versioned evidence root: 0.6.3 diag evidence lives under verification-0.6.3-beta1
# (the 0.6.3 release reuses the 0.6.3-beta1 build 2 product tree); 0.6.4/0.6.5/0.6.6 use verification-<version> (0.6.4 -> verification-0.6.4/...; 0.6.5/0.6.6 -> verification-0.6.5|0.6.6/...). Never
# default to the removed verification-0.6.1/ tree or the official 0.6.3/0.6.4/0.6.5
# release evidence.
default_evidence_root_for_version() {
  case "$1" in
    0.6.3) printf '%s\n' "/mnt/data/3ds2apple/verification-0.6.3-beta1/local-play/real-game/uds-trace" ;;
    0.6.4) printf '%s\n' "/mnt/data/3ds2apple/verification-0.6.4/local-play/real-game/uds-trace" ;;
     0.6.5) printf '%s\n' "/mnt/data/3ds2apple/verification-0.6.5/local-play/real-game/uds-trace" ;;
    0.6.6) printf '%s\n' "/mnt/data/3ds2apple/verification-0.6.6/local-play/real-game/uds-trace" ;;
    0.6.7) printf '%s\n' "/mnt/data/3ds2apple/verification-0.6.7/local-play/real-game/uds-trace" ;;
    *)     printf '%s\n' "/mnt/data/3ds2apple/verification-$1/local-play/real-game/uds-trace" ;;
  esac
}

usage() {
  cat <<'EOF'
azahar-round.sh — 0.6.7 Azahar diag shell one-command pipeline (MHXX-only default)

Usage:
  azahar-round.sh build  (--expect FILE | --round NNNN [markers...]) [options]
  azahar-round.sh plan   (--expect FILE | --round NNNN [markers...]) [options]
  azahar-round.sh verify [verify_uds_ipa.py args]
  azahar-round.sh help

Build inputs (either an expect JSON or CLI flags):
  --expect FILE          Expect spec (see launcher/tools/azahar/rounds/0015-066b1.json).
  --round NNNN[-variant] Round = patch group number (leading 4 digits), optional -variant
                         suffix, e.g. 0015-066b1 or 0015-066b1-<variant> (patch
                         0013-*.patch, GROUPS row 13, T1_13; full label used for
                         task/evidence/IPA).
  --mode mhxx|5game      Default mhxx (MHXX-only); 5game for regular 5-game shell.
  --version VER          Package/evidence version; expect.version wins in expect mode,
                         CLI mode default: AZAHAR_VERSION or 0.6.7.
  --base-commit SHA      default: current git HEAD (must be in repo history).
  --patch FILE           default: auto-discover ios/zakuro-ios/patches/<round>-*.patch at base.
  --t1 SHA               default: parse T1_<row> from GROUPS.md at base.
  --total N              default: count of *.patch in patches/ at base.
  --patch-sha SHA        default: compute sha256 of patch at base.
  --new-markers "A|B"    markers that must appear (>=1) in the main binary.
  --gone-markers "C|D"   markers that must be 0 (CLI mode adds the legacy 0072 deprecated
                         set; expect files carry explicit markers).
  --retain-from ROUND    reuse retained+new markers from rounds/<round>.json (or evidence expect).
  --retained-markers "E|F"  extra markers expected exactly once.
  --literal "name=spec"  extra count rule, e.g. --literal "connect success node=>=1"; repeatable.
  --titles "ID1,ID2"     override payload titles (default mhxx: 0004000000197100; 5game: all 5).
  --qa-focus-file FILE   QA test-focus bullets for the evidence README (one per line).

Build options:
  --evidence-dir DIR     default: <evidence-root>/build-<mode>-azahar-<round>/
  --evidence-root DIR    default: AZAHAR_EVIDENCE_ROOT or versioned (0.6.7 -> verification-0.6.7/...; 0.6.6 -> verification-0.6.6/...; 0.6.5 -> verification-0.6.5/...; 0.6.4 -> verification-0.6.4/.....; 0.6.3 -> verification-0.6.3-beta1/...)
  --ref-root DIR         reference signed IPA root for full verify (0.6.7 default: the A-only new ref
                         /mnt/data/3ds2apple/verification-0.6.7/ref-0.6.3-067; other versions: evidence root)
  --task-dir DIR         default: /mnt/data/tmp/task<round>
  --force                move an existing evidence dir to .bak-<timestamp> before building
  --keep-vm              leave VM running after finish/failure (debug)
  --skip-sign            stop after unsigned IPA + pre-sign check (no plumesign)
  --dry-run / --plan     preflight + plan only; never boots VM, never signs
  --t1-ref-dir DIR       reference patched Zakuro tree for T1 check (default: auto-match under /mnt/data/3ds2apple/toolchain/mac/t1-refs)
  --no-t1-ref            skip T1 reference tree check
  --bundle-id ID         expected CFBundleIdentifier (default: expect.bundle_id, env AZAHAR_BUNDLE_ID,
                         or com.kratos.3ds2apple; only the legacy id or the approved suffix
                         com.kratos.3ds2apple.Y9G6H5HXCS are accepted)
  --application-identifier ID  expected profile application-identifier (default: expect.application_identifier,
                         env AZAHAR_APP_ID, or Y9G6H5HXCS.<bundle-id>; must be exact, no wildcard)

Environment:
  AZAHAR_EVIDENCE_ROOT  evidence root override (default: versioned; 0.6.7 -> verification-0.6.7/.../uds-trace; 0.6.6 -> verification-0.6.6/...; 0.6.5 -> verification-0.6.5/...; 0.6.4 -> verification-0.6.4/...; 0.6.3 -> verification-0.6.3-beta1/...)
  AZAHAR_REF_ROOT      reference root override for full verify (0.6.7 default: verification-0.6.7/ref-0.6.3-067; other versions: evidence root)
  AZAHAR_T1_REFS_ROOT   durable T1 reference root (default: /mnt/data/3ds2apple/toolchain/mac/t1-refs)
  AZAHAR_VERSION        default version in CLI mode when --version is omitted (default: 0.6.7)
  AZAHAR_PLUMESIGN      explicit plumesign binary (checked when signing/planning)
  AZAHAR_BUNDLE_ID      bundle id override for the 0.6.7 suffix round (default: com.kratos.3ds2apple)
  AZAHAR_APP_ID         application-identifier override (default: Y9G6H5HXCS.<bundle-id>; exact only)
  AZAHAR_MAIN_REPO      main checkout override (default: derived from the git common dir)
  When run from a git worktree, VM scripts and the gitignored vendor plumesign
  fall back to the main checkout automatically.

Typical round (one command):
  launcher/tools/azahar/azahar-round.sh plan --expect launcher/tools/azahar/rounds/0015-066b1.json
  launcher/tools/azahar/azahar-round.sh build --expect launcher/tools/azahar/rounds/<new-expect>.json \
      --evidence-root <new-evidence-root>/local-play/real-game/uds-trace \
      --t1-ref-dir /mnt/data/3ds2apple/toolchain/mac/t1-refs/uds-<group>-<variant>-ref
  launcher/tools/azahar/azahar-round.sh build --round 0014 --t1 <sha> \
      --new-markers "marker A|marker B" --gone-markers "removed marker C" --retain-from 0015-066b1 \
      --qa-focus-file /mnt/data/tmp/task0014/qa-focus.txt

After build: signed IPA, verify-uds.txt (VERIFY_OK True), README.md in evidence dir;
final summary lines are printed and appended to <task-dir>/summary.txt.
EOF
}

# ------------------------------------------------------------------ options
CMD="${1:-help}"
[[ $# -gt 0 ]] && shift || true
# 0.6.7 fix-only: default to the A-only new ref root when the caller targets round 0015-067b1
# and did not choose a ref (--ref-root/--ref-ipa/--allow-no-ref). Explicit flags always win.
if [[ "$CMD" == "verify" ]]; then
  _v_has_ref=0; _v_is_067=0
  for _v_arg in "$@"; do
    case "$_v_arg" in
      --ref-root|--ref-root=*|--ref-ipa|--ref-ipa=*|--allow-no-ref) _v_has_ref=1 ;;
      *0015-067b1*) _v_is_067=1 ;;
    esac
  done
  if [[ "$_v_has_ref" == 0 ]]; then
    if [[ -n "${AZAHAR_REF_ROOT:-}" ]]; then
      # AZAHAR_REF_ROOT applies to the verify subcommand too (explicit --ref-root/--ref-ipa/--allow-no-ref win)
      set -- "$@" --ref-root "$AZAHAR_REF_ROOT"
    elif [[ "$_v_is_067" == 1 ]]; then
      set -- "$@" --ref-root /mnt/data/3ds2apple/verification-0.6.7/ref-0.6.3-067
    fi
  fi
  exec python3 "$VERIFY_PY" "$@"
fi
DRY_RUN=0
if [[ "$CMD" == "plan" || "$CMD" == "preflight" ]]; then
  DRY_RUN=1; CMD=build
fi
[[ "$CMD" == "build" ]] || { usage; exit 0; }

ROUND=""; MODE="mhxx"; MODE_SET=0; BASE=""; EXPECT_FILE=""; EVID_DIR=""; EVIDENCE_ROOT_OPT=""; TASK_DIR=""
PATCH_OPT=""; PATCH_SHA_OPT=""; T1_OPT=""; TOTAL_OPT=""; TITLES_OPT=""; QA_FOCUS_FILE=""
NEW_MARKERS=""; GONE_MARKERS=""; RETAINED_MARKERS=""; RETAIN_FROM=""; LITERALS=()
KEEP_VM=0; FORCE=0; SKIP_SIGN=0; T1_REF_DIR=""; NO_T1_REF=0; VERSION=""; REF_ROOT_OPT=""
BUNDLE_ID_OPT=""; APP_IDENTIFIER_OPT=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --round) ROUND="$2"; shift 2 ;;
    --mode) MODE="$2"; MODE_SET=1; shift 2 ;;
    --base-commit) BASE="$2"; shift 2 ;;
    --version) VERSION="$2"; shift 2 ;;
    --ref-root) REF_ROOT_OPT="$2"; shift 2 ;;
    --expect|--expect-file) EXPECT_FILE="$2"; shift 2 ;;
    --patch) PATCH_OPT="$2"; shift 2 ;;
    --patch-sha) PATCH_SHA_OPT="$2"; shift 2 ;;
    --t1) T1_OPT="$2"; shift 2 ;;
    --total) TOTAL_OPT="$2"; shift 2 ;;
    --titles) TITLES_OPT="$2"; shift 2 ;;
    --qa-focus-file) QA_FOCUS_FILE="$2"; shift 2 ;;
    --new-markers) NEW_MARKERS="$2"; shift 2 ;;
    --gone-markers) GONE_MARKERS="$2"; shift 2 ;;
    --retained-markers) RETAINED_MARKERS="$2"; shift 2 ;;
    --retain-from) RETAIN_FROM="$2"; shift 2 ;;
    --literal) LITERALS+=("$2"); shift 2 ;;
    --evidence-dir) EVID_DIR="$2"; shift 2 ;;
    --evidence-root) EVIDENCE_ROOT_OPT="$2"; shift 2 ;;
    --task-dir) TASK_DIR="$2"; shift 2 ;;
    --force) FORCE=1; shift ;;
    --keep-vm) KEEP_VM=1; shift ;;
    --skip-sign) SKIP_SIGN=1; shift ;;
    --dry-run|--preflight-only) DRY_RUN=1; shift ;;
    --t1-ref-dir) T1_REF_DIR="$2"; shift 2 ;;
    --no-t1-ref) NO_T1_REF=1; shift ;;
    --bundle-id) BUNDLE_ID_OPT="$2"; shift 2 ;;
    --application-identifier) APP_IDENTIFIER_OPT="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) die "unknown option: $1 (try --help)" ;;
  esac
done
[[ -n "$EVIDENCE_ROOT_OPT" ]] && EVIDENCE_ROOT="$EVIDENCE_ROOT_OPT"

# ------------------------------------------------------------------ helpers
git_repo() { git -C "$REPO_ROOT" "$@"; }
sha256_file() { sha256sum "$1" | awk '{print $1}'; }
sha256_stdin() { sha256sum | awk '{print $1}'; }

ssh_vm() {
  ssh -i "$SSH_KEY" -p "$VM_PORT" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
      -o LogLevel=ERROR -o BatchMode=yes -o ConnectTimeout="${SSH_CONNECT_TIMEOUT:-10}" "$VM_HOST" "$@"
}
scp_to_vm() {
  scp -q -i "$SSH_KEY" -P "$VM_PORT" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
      -o LogLevel=ERROR -o BatchMode=yes "$@"
}
vm_ssh_ok() { ssh_vm 'echo READY' 2>/dev/null | grep -qx READY; }
vm_qemu_pids() { pgrep -f '^qemu-system-x86_64' 2>/dev/null || true; }
vm_quit() { echo quit | socat - UNIX-CONNECT:"$MONITOR_SOCK" >/dev/null 2>&1 || true; }
vm_wait_stopped() {
  local i
  for i in $(seq 1 45); do
    [[ -z "$(vm_qemu_pids)" ]] && break
    sleep 2
  done
  sleep 1
}

CURRENT_STAGE="init"; VM_TOUCHED=0; CLEANUP_DONE=0; EVID=""; SKIP_SIGN_FINAL=0
kv_get() { awk -F= -v k="$1" '$1==k{sub(/^[^=]*=/,""); print; exit}' "$TASK_DIR/kv.txt" 2>/dev/null || true; }

shutdown_vm_and_record() {
  local now q p
  [[ "$CLEANUP_DONE" == 1 ]] && return 0
  CLEANUP_DONE=1
  say "shutting down VM..."
  if vm_ssh_ok; then
    ssh_vm "rm -rf ~/task$ROUND/app /tmp/zk-t1-*" >/dev/null 2>&1 || true
  fi
  vm_quit
  vm_wait_stopped
  if [[ -n "$(vm_qemu_pids)" ]]; then
    warn "qemu still present after monitor quit; pkill"
    pkill -f '^qemu-system-x86_64' || true
    sleep 3
  fi
  rm -f "$MONITOR_SOCK" 2>/dev/null || true
  now=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  q=$(vm_qemu_pids)
  if [[ -z "$q" ]]; then q="none"; fi
  p=$(ss -ltnp 2>/dev/null | grep -E ':2222|:5901' || true)
  if [[ -n "$p" ]]; then p="OPEN: $p"; else p="closed"; fi
  if [[ -n "$EVID" && -d "$EVID" ]]; then
    {
      echo "timestamp_utc=$now"
      echo "qemu=$q"
      echo "ports=$p"
      echo "monitor_sock=$([[ -e "$MONITOR_SOCK" ]] && echo present || echo absent)"
    } > "$EVID/vm-shutdown.txt"
  fi
  say "VM shutdown recorded: qemu=$q ports=$p"
  if [[ "$q" != "none" || "$p" != "closed" ]]; then
    warn "VM shutdown verification failed (qemu=$q ports=$p)"
    return 1
  fi
  return 0
}
on_exit() {
  local rc=$?
  if [[ "$rc" -ne 0 && "$VM_TOUCHED" == 1 && "$KEEP_VM" != 1 && "$CLEANUP_DONE" != 1 ]]; then
    warn "build failed at stage $CURRENT_STAGE (exit $rc); shutting down VM (use --keep-vm to keep it)"
    shutdown_vm_and_record || true
  fi
  exit "$rc"
}
trap on_exit EXIT

vm_ensure_ready() {
  local attempt i
  if vm_ssh_ok; then
    say "VM already running and SSH-ready (reuse)"
    VM_TOUCHED=1
    return 0
  fi
  for attempt in 1 2 3; do
    if [[ -n "$(vm_qemu_pids)" ]]; then
      say "VM process present but SSH not ready; resetting stuck VM (attempt $attempt)"
      vm_quit; vm_wait_stopped
      if [[ -n "$(vm_qemu_pids)" ]]; then pkill -f '^qemu-system-x86_64' || true; sleep 2; fi
      rm -f "$MONITOR_SOCK" 2>/dev/null || true
    fi
    if [[ -z "$(vm_qemu_pids)" ]]; then rm -f "$MONITOR_SOCK" 2>/dev/null || true; fi
    say "booting macOS VM (attempt $attempt)"
    bash "$BOOT_SCRIPT" > "$TASK_DIR/vm-boot-attempt$attempt.log" 2>&1 || true
    VM_TOUCHED=1
    for i in $(seq 1 40); do
      if vm_ssh_ok; then
        say "VM SSH ready (attempt $attempt, poll $i)"
        return 0
      fi
      if (( i >= 5 && i % 5 == 0 )); then
        if tail -c 2000 "$SERIAL_LOG" 2>/dev/null | tr -d '\000' | grep -q 'Failed to start image - Already started'; then
          warn "OpenCore stuck detected in serial log; resetting VM and retrying"
          break
        fi
      fi
      sleep 4
    done
    warn "VM boot attempt $attempt timed out; serial tail:"
    tail -c 500 "$SERIAL_LOG" 2>/dev/null | tr -d '\000' | tail -4 >&2 || true
  done
  die "VM did not become SSH-ready after 3 boot attempts"
}

compute_t1_ref() {
  local dir="$1" idx tree
  idx=$(mktemp /tmp/azahar-t1-idx.XXXXXX)
  rm -f "$idx"
  GIT_INDEX_FILE="$idx" git -C "$dir" read-tree HEAD
  GIT_INDEX_FILE="$idx" git -C "$dir" add -A -- . ':(exclude)target' >/dev/null 2>&1 || true
  tree=$(GIT_INDEX_FILE="$idx" git -C "$dir" write-tree)
  rm -f "$idx"
  echo "$tree"
}

parse_patch_after_prefix() {
  local patch_text="$1"
  printf '%s\n' "$patch_text" | awk '
    /^diff --git a\/crates\/zakuro-core\/src\/services\/uds\.rs / { in_uds=1; next }
    /^diff --git / { if (in_uds) exit; next }
    in_uds && /^index [0-9a-f]+\.\.([0-9a-f]+)/ {
      line=$0; sub(/^index [0-9a-f]+\.\./, "", line); sub(/ .*/, "", line); print line; exit
    }'
}

# ------------------------------------------------------------------ resolve expect / metadata
if [[ -n "$EXPECT_FILE" ]]; then
  [[ -f "$EXPECT_FILE" ]] || die "expect file not found: $EXPECT_FILE"
  EXPECT_FILE="$(cd "$(dirname "$EXPECT_FILE")" && pwd)/$(basename "$EXPECT_FILE")"
  read -r EX_ROUND EX_MODE EX_BASE EX_TITLES EX_VERSION <<< "$(python3 - "$EXPECT_FILE" <<'PY'
import json, sys
e = json.load(open(sys.argv[1], encoding='utf-8'))
print(e.get('round',''), e.get('mode','mhxx'), e.get('base_commit',''), ','.join(e.get('titles') or []), e.get('version','0.6.7'))
PY
)"
  [[ -n "$EX_ROUND" ]] || die "expect file has no round: $EXPECT_FILE"
  [[ -z "$ROUND" || "$ROUND" == "$EX_ROUND" ]] || die "--round $ROUND conflicts with expect.round $EX_ROUND"
  ROUND="$EX_ROUND"
  if [[ "$MODE_SET" == 1 && "$MODE" != "$EX_MODE" ]]; then warn "--mode $MODE overridden by expect.mode $EX_MODE"; fi
  MODE="$EX_MODE"
  [[ -z "$BASE" || "$BASE" == "$EX_BASE" ]] || die "--base-commit $BASE conflicts with expect.base_commit $EX_BASE"
  BASE="$EX_BASE"
  if [[ -n "$VERSION" && "$VERSION" != "$EX_VERSION" ]]; then die "--version $VERSION conflicts with expect.version $EX_VERSION"; fi
  VERSION="$EX_VERSION"
  if [[ -n "$EX_TITLES" ]]; then
    [[ -z "$TITLES_OPT" ]] && TITLES_OPT="$EX_TITLES"
    [[ "$TITLES_OPT" == "$EX_TITLES" ]] || die "--titles $TITLES_OPT conflicts with expect.titles $EX_TITLES"
  fi
  if [[ -n "$NEW_MARKERS$GONE_MARKERS$RETAINED_MARKERS$RETAIN_FROM" ]]; then die "use either --expect or marker CLI flags"; fi
else
  [[ -n "$ROUND" ]] || die "--round is required (or pass --expect FILE)"
  [[ "$ROUND" =~ ^[0-9]{4}(-[a-z0-9]+)*$ ]] || die "--round must be NNNN or NNNN-<variant> (e.g. 0015, 0018-ui)"
fi
ROUND_NUM="${ROUND%%-*}"
[[ "$ROUND_NUM" =~ ^[0-9]{4}$ ]] || die "--round must start with a 4-digit patch group (e.g. 0015 or 0018-ui)"
if [[ -z "$VERSION" ]]; then VERSION="${AZAHAR_VERSION:-0.6.7}"; fi
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+([-.][A-Za-z0-9]+)?$ ]] || die "invalid version: $VERSION (use --version 0.6.7 or expect.version)"
# Identity override: default is the legacy app id; the 0.6.7 suffix round opts in
# via --bundle-id/AZAHAR_BUNDLE_ID (+ --application-identifier/AZAHAR_APP_ID).
DEFAULT_BUNDLE_ID="com.kratos.3ds2apple"
SUFFIX_BUNDLE_ID="com.kratos.3ds2apple.Y9G6H5HXCS"
EX_BUNDLE_ID=""; EX_APP_ID=""
if [[ -n "$EXPECT_FILE" ]]; then
  read -r EX_BUNDLE_ID EX_APP_ID <<< "$(python3 - "$EXPECT_FILE" <<'PY'
import json, sys
e = json.load(open(sys.argv[1], encoding='utf-8'))
print(e.get('bundle_id', ''), e.get('application_identifier', ''))
PY
)"
fi
BUNDLE_ID="${BUNDLE_ID_OPT:-${AZAHAR_BUNDLE_ID:-${EX_BUNDLE_ID:-$DEFAULT_BUNDLE_ID}}}"
[[ "$BUNDLE_ID" == "$DEFAULT_BUNDLE_ID" || "$BUNDLE_ID" == "$SUFFIX_BUNDLE_ID" ]] || die "unsupported bundle id: $BUNDLE_ID (only $DEFAULT_BUNDLE_ID or approved suffix $SUFFIX_BUNDLE_ID)"
APP_IDENTIFIER="${APP_IDENTIFIER_OPT:-${AZAHAR_APP_ID:-${EX_APP_ID:-Y9G6H5HXCS.$BUNDLE_ID}}}"
[[ "$APP_IDENTIFIER" == "Y9G6H5HXCS.$BUNDLE_ID" ]] || die "application identifier $APP_IDENTIFIER must be exactly Y9G6H5HXCS.$BUNDLE_ID (no wildcard/other)"
BUNDLE_OVERRIDE=0; [[ "$BUNDLE_ID" != "$DEFAULT_BUNDLE_ID" ]] && BUNDLE_OVERRIDE=1
VERIFY_ID_ARGS=(); [[ "$BUNDLE_OVERRIDE" == 1 ]] && VERIFY_ID_ARGS+=(--bundle-id "$BUNDLE_ID" --application-identifier "$APP_IDENTIFIER")
# Evidence root precedence: --evidence-root (applied above) > AZAHAR_EVIDENCE_ROOT > versioned default.
# 0.6.3 diag evidence lives under verification-0.6.3-beta1; 0.6.4+ use verification-<VERSION> (0.6.5/0.6.6 retained).
if [[ -z "$EVIDENCE_ROOT" ]]; then EVIDENCE_ROOT="$(default_evidence_root_for_version "$VERSION")"; fi
# Reference signed IPAs for full verify: --ref-root, else the evidence root itself (no cross-version
# fallback: the old 0.6.1 evidence root and its reference IPAs were removed by the 2026-12-21 cleanup).
# 0.6.7 fix-only: default ref root = the A-only new ref (verification-0.6.7/ref-0.6.3-067);
# --ref-root > AZAHAR_REF_ROOT > 0.6.7 default > evidence root. Always printed as ref_root=.
if [[ -z "$REF_ROOT_OPT" && -z "${AZAHAR_REF_ROOT:-}" && "$VERSION" == "0.6.7" ]]; then
  REF_ROOT="/mnt/data/3ds2apple/verification-0.6.7/ref-0.6.3-067"
else
  REF_ROOT="${REF_ROOT_OPT:-${AZAHAR_REF_ROOT:-$EVIDENCE_ROOT}}"
fi
[[ "$ROUND" =~ ^[0-9]{4}(-[a-z0-9]+)*$ ]] || die "--round format: NNNN or NNNN-<variant> (e.g. 0018-ui)"

if [[ -z "$BASE" ]]; then BASE="$(git_repo rev-parse HEAD)"; fi
git_repo cat-file -e "$BASE^{commit}" 2>/dev/null || die "base commit not found in repo: $BASE"
if [[ -n "$TITLES_OPT" ]]; then TITLES="$TITLES_OPT"; elif [[ "$MODE" == "mhxx" ]]; then TITLES="$MHXX_TITLE"; elif [[ "$MODE" == "5game" ]]; then TITLES="$ALL_TITLES"; else die "unknown --mode $MODE"; fi
TITLE_COUNT=$(awk -F, '{print NF}' <<< "$TITLES")
LABEL="$MODE"
DIR_PREFIX="build-$MODE-azahar"
IPA_BASE="3ds2apple-qa-$VERSION-azahar-$ROUND-$LABEL"
UNSIGNED_NAME="$IPA_BASE.ipa"; SIGNED_NAME="$IPA_BASE-signed.ipa"
[[ -z "$TASK_DIR" ]] && TASK_DIR="$TMP_ROOT/task$ROUND"
[[ -z "$EVID_DIR" ]] && EVID_DIR="$EVIDENCE_ROOT/$DIR_PREFIX-$ROUND"
STAGE_DIR="$TMP_ROOT/task$ROUND-stage"
mkdir -p "$TASK_DIR"
KV_FILE="$TASK_DIR/kv.txt"

# ---- patch / GROUPS / T1 metadata at base
PATCH_REL=""
if [[ -n "$PATCH_OPT" ]]; then
  PATCH_REL="$PATCH_OPT"
  PATCH_REL="${PATCH_REL#./}"
else
  PATCHES=$(git_repo ls-tree -r --name-only "$BASE" -- ios/zakuro-ios/patches/ | grep -E "^ios/zakuro-ios/patches/$ROUND_NUM-.*\.patch$" || true)
  [[ -n "$PATCHES" ]] || die "no ios/zakuro-ios/patches/$ROUND_NUM-*.patch at base $BASE"
  COUNT=$(printf '%s\n' "$PATCHES" | grep -c . || true)
  [[ "$COUNT" == 1 ]] || die "ambiguous patch for group $ROUND_NUM at $BASE: $PATCHES"
  PATCH_REL="$PATCHES"
fi
git_repo cat-file -e "$BASE:$PATCH_REL" 2>/dev/null || die "patch not present at base $BASE: $PATCH_REL"
PATCH_TEXT=$(git_repo show "$BASE:$PATCH_REL")
PATCH_SHA_FOUND=$(git_repo show "$BASE:$PATCH_REL" | sha256sum | awk '{print $1}')
PATCH_LINES=$(git_repo show "$BASE:$PATCH_REL" | wc -l | tr -d ' ')
TOTAL_FOUND=$(git_repo ls-tree -r --name-only "$BASE" -- ios/zakuro-ios/patches/ | grep -c '\.patch$' || true)
ROW=$((10#$ROUND_NUM))
GROUPS_MD=$(git_repo show "$BASE:ios/zakuro-ios/patches/GROUPS.md")
# 0.6.6+ GROUPS.md lists new groups as bullet rows under the version section
# ("- **0015-cheats.patch**：**422 行 / 24,515 B / sha256 `...`**；T1_15 ..."),
# while 0010-0013 use the 5-column mapping table. Accept either form.
GROUPS_TABLE_ROW=$(printf '%s' "$GROUPS_MD" | grep -E "^\| $ROW \| $ROUND_NUM-" | head -1 || true)
GROUPS_BULLET_ROW=""
if [[ -z "$GROUPS_TABLE_ROW" ]]; then
  GROUPS_BULLET_ROW=$(printf '%s\n' "$GROUPS_MD" | grep -E "^- \*\*$ROUND_NUM-.*\.patch\*\*" | head -1 || true)
fi
GROUPS_ROW_FOUND="${GROUPS_TABLE_ROW:-$GROUPS_BULLET_ROW}"
[[ -n "$GROUPS_ROW_FOUND" ]] || die "GROUPS.md row $ROW ($ROUND_NUM) missing at base $BASE (table row or bullet row)"
T1_FOUND=$(printf '%s' "$GROUPS_MD" | grep -oE "T1_$ROW=[0-9a-f]{40}" | tail -1 | cut -d= -f2 || true)
# Post-consolidation GROUPS.md (0010-0015): boundary T1 lives in the 6th column
# of the mapping table row ("| 15 | 0015-... | ... | `T1hash` | ...").
if [[ -z "$T1_FOUND" && -n "$GROUPS_TABLE_ROW" ]]; then
  T1_FOUND=$(printf '%s\n' "$GROUPS_TABLE_ROW" | awk -F'|' '{print $6}' | grep -oE '[0-9a-f]{40}' | head -1 || true)
fi
# "T1_<row> = `hash`" form: require the hash right after '=' (a prose row
# like "旧 T1_17 = 同值" must not borrow an earlier hash on the same line).
if [[ -z "$T1_FOUND" ]]; then
  T1_FOUND=$(printf '%s' "$GROUPS_MD" | grep -oE "T1_$ROW[[:space:]]*=[[:space:]]*[^0-9a-f]{0,4}[0-9a-f]{40}" | grep -oE '[0-9a-f]{40}' | tail -1 || true)
fi
# L4-2 rows (0016+): "T1_16 `...` -> **T1_17 `hash`**" (no '=' at all).
# Use the LAST match: GROUPS lists historical boundary T1s first and the
# current/final T1 for the row last (e.g. round 0012 baseline vs L4-4 final).
if [[ -z "$T1_FOUND" ]]; then
  T1_FOUND=$(printf '%s' "$GROUPS_MD" | grep -oE "T1_$ROW[^0-9a-f]{0,24}[0-9a-f]{40}" | tail -1 | grep -oE '[0-9a-f]{40}' | tail -1 || true)
fi
# All T1_<row> hashes mentioned in GROUPS (historical + final); used to resolve
# prose where both old and new T1 values appear with "T1_<row> = ..." forms.
T1_ALL=$(printf '%s' "$GROUPS_MD" | grep -oE "T1_$ROW[^0-9a-f]{0,24}[0-9a-f]{40}" | grep -oE '[0-9a-f]{40}' | sort -u | tr '\n' ' ')
AFTER_PREFIX=$(parse_patch_after_prefix "$PATCH_TEXT" || true)

if [[ -n "$PATCH_SHA_OPT" && "$PATCH_SHA_OPT" != "$PATCH_SHA_FOUND" ]]; then die "--patch-sha $PATCH_SHA_OPT != computed $PATCH_SHA_FOUND"; fi
if [[ -n "$TOTAL_OPT" && "$TOTAL_OPT" != "$TOTAL_FOUND" ]]; then die "--total $TOTAL_OPT != patch count at base $TOTAL_FOUND"; fi
if [[ -n "$T1_OPT" && -n "$T1_FOUND" && "$T1_OPT" != "$T1_FOUND" ]]; then die "--t1 $T1_OPT != GROUPS T1_$ROW $T1_FOUND"; fi
if [[ -n "$T1_OPT" ]]; then T1="$T1_OPT"; else T1="$T1_FOUND"; fi
# Ambiguous GROUPS prose (historical + final T1 on different lines, e.g. the
# 0.6.2-beta1 transition): if the expect's patch.t1 is one of the T1_<row>
# hashes listed in GROUPS, use the expect value; the T1 reference-tree check
# below still materializes and verifies it against the strict-applied tree.
if [[ -n "$EXPECT_FILE" ]]; then
  EX_T1=$(python3 -c 'import json,sys; print((json.load(open(sys.argv[1], encoding="utf-8"))["patch"] or {}).get("t1",""))' "$EXPECT_FILE" 2>/dev/null || true)
  if [[ -n "$EX_T1" ]]; then
    [[ -n "$T1_OPT" && "$T1_OPT" != "$EX_T1" ]] && die "--t1 $T1_OPT != expect patch.t1 $EX_T1"
    if [[ " $T1_ALL " == *" $EX_T1 "* ]]; then
      if [[ -n "$T1" && "$T1" != "$EX_T1" ]]; then warn "GROUPS T1_$ROW is ambiguous (parsed ${T1:0:12}...); expect patch.t1=${EX_T1:0:12}... matches a listed T1_$ROW value; using expect value (T1 ref tree still checked)"; fi
      T1="$EX_T1"
    else
      die "expect patch.t1 $EX_T1 not among T1_$ROW values in GROUPS at base $BASE ($T1_ALL)"
    fi
  fi
fi
[[ -n "$T1" ]] || warn "T1_$ROW not found in GROUPS.md at base and --t1 not given"
PATCH_SHA="$PATCH_SHA_FOUND"; TOTAL="$TOTAL_FOUND"

if [[ -n "$EXPECT_FILE" ]]; then
  python3 - "$EXPECT_FILE" "$PATCH_REL" "$PATCH_SHA" "$TOTAL" "$T1" <<'PY'
import json, sys
e = json.load(open(sys.argv[1], encoding='utf-8'))
p = e.get('patch') or {}
errs = []
if p.get('file') and p['file'] != sys.argv[2]: errs.append('patch.file %r != %r' % (p['file'], sys.argv[2]))
if p.get('sha256') and p['sha256'] != sys.argv[3]: errs.append('patch.sha256 mismatch')
if p.get('total_groups') and int(p['total_groups']) != int(sys.argv[4]): errs.append('patch.total_groups mismatch')
if p.get('t1') and sys.argv[5] and p['t1'] != sys.argv[5]: errs.append('patch.t1 mismatch')
if errs:
    sys.stderr.write('expect vs base mismatch: ' + '; '.join(errs) + chr(10)); sys.exit(1)
PY
else
  : > "$TASK_DIR/cli-new.txt"; : > "$TASK_DIR/cli-gone.txt"; : > "$TASK_DIR/cli-retained.txt"; : > "$TASK_DIR/cli-literals.txt"; : > "$TASK_DIR/cli-qa-focus.txt"
  if [[ -n "$NEW_MARKERS" ]]; then printf '%s' "$NEW_MARKERS" | tr '|' '\n' | sed '/^$/d' > "$TASK_DIR/cli-new.txt"; fi
  if [[ -n "$GONE_MARKERS" ]]; then printf '%s' "$GONE_MARKERS" | tr '|' '\n' | sed '/^$/d' > "$TASK_DIR/cli-gone.txt"; fi
  if [[ -n "$RETAINED_MARKERS" ]]; then printf '%s' "$RETAINED_MARKERS" | tr '|' '\n' | sed '/^$/d' > "$TASK_DIR/cli-retained.txt"; fi
  if [[ "${#LITERALS[@]}" -gt 0 ]]; then printf '%s\n' "${LITERALS[@]}" > "$TASK_DIR/cli-literals.txt"; fi
  if [[ -n "$QA_FOCUS_FILE" ]]; then cp "$QA_FOCUS_FILE" "$TASK_DIR/cli-qa-focus.txt"; fi
  RETAIN_PATH=""
  if [[ -n "$RETAIN_FROM" ]]; then
    if [[ -f "$ROUNDS_DIR/$RETAIN_FROM.json" ]]; then RETAIN_PATH="$ROUNDS_DIR/$RETAIN_FROM.json"
    elif [[ -f "$EVIDENCE_ROOT/build-5game-azahar-$RETAIN_FROM/expect.json" ]]; then RETAIN_PATH="$EVIDENCE_ROOT/build-5game-azahar-$RETAIN_FROM/expect.json"
    elif [[ -f "$EVIDENCE_ROOT/build-mhxx-azahar-$RETAIN_FROM/expect.json" ]]; then RETAIN_PATH="$EVIDENCE_ROOT/build-mhxx-azahar-$RETAIN_FROM/expect.json"
    else die "--retain-from $RETAIN_FROM: no rounds/$RETAIN_FROM.json or evidence expect.json found"; fi
  fi
  python3 - "$TASK_DIR" "$ROUND" "$MODE" "$BASE" "$PATCH_REL" "$PATCH_SHA" "$TOTAL" "$T1" "$PATCH_LINES" "$TITLES" "$RETAIN_PATH" <<'PY'
import json, pathlib, sys
task = pathlib.Path(sys.argv[1])
round_id, mode, base, patch_rel, patch_sha, total, t1, patch_lines, titles, retain_path = sys.argv[2:12]
# CLI-mode legacy defaults (pre-consolidation 0072 baseline). Expect files (0015+)
# carry explicit new/retained/gone/literals; these are only used when building from
# --new-markers/--retain-from CLI flags without --expect.
DEPRECATED = {
    "warmup host status peers=": 0, "placeholder=": 0, "guest_52_seen": 0,
    "guest READY: node2 hidden": 0, "first guest 52": 0,
    "host 176 peer_count 2->1 before first guest 52": 0, "guest READY: host internal 1 node": 0,
    "GetNodeInformation id=2 hidden": 0,
}
RETAINED_0072 = {
    "guest fast 112 disabled": 1, "guest fast keepalive disabled": 1,
    "host begin waiting_guest_ready": 1, "host appdata deferred at READY": 1,
    "host post-set flush beacon_len=": 1, "drop pre-guest 176 for unconnected guest": 1,
    "host 40 buffered until 112": 1, "host 40 burst-before-112": 1,
    "host ready guest-joined status": 1, "reason=guest-ready": 1, "auth node2 guest-joined": 1,
    "real_guest=": 1, "queued=": 1,
}
def lines(p):
    return [x.strip() for x in p.read_text(encoding='utf-8').splitlines() if x.strip()] if p.is_file() else []
new_names = lines(task / 'cli-new.txt')
gone_names = lines(task / 'cli-gone.txt')
extra_ret = lines(task / 'cli-retained.txt')
literal_lines = lines(task / 'cli-literals.txt')
qa = lines(task / 'cli-qa-focus.txt')
if not new_names:
    sys.stderr.write('error: --new-markers is required when using CLI flags (or pass --expect FILE)' + chr(10)); sys.exit(1)
new = {n: '>=1' for n in new_names}
gone = dict(DEPRECATED)
gone.update({n: 0 for n in gone_names})
retained = {}
if retain_path:
    prev = json.load(open(retain_path, encoding='utf-8'))
    pm = prev.get('markers', {})
    for k, v in (pm.get('retained') or {}).items(): retained[k] = v
    for k, v in (pm.get('new') or {}).items(): retained[k] = v
    for k in list(retained):
        if k in gone or k in new: retained.pop(k, None)
else:
    retained.update(RETAINED_0072)
retained.update({n: 1 for n in extra_ret if n not in new and n not in gone})
literals = {}
for ln in literal_lines:
    if '=' not in ln:
        sys.stderr.write('error: --literal expects name=spec, got %r' % ln + chr(10)); sys.exit(1)
    k, v = ln.split('=', 1)
    try: v = int(v)
    except ValueError: pass
    literals[k.strip()] = v
exp = {
  "schema": 1, "round": round_id, "mode": mode, "base_commit": base,
  "patch": {"file": patch_rel, "sha256": patch_sha, "lines": int(patch_lines), "total_groups": int(total), "t1": t1 or ""},
  "titles": titles.split(','),
  "markers": {"new": new, "retained": retained, "gone": gone, "literals": literals},
  "ref_rounds": [],
  "profile": {"device_count": 2, "require_same_devices_as_ref": True},
  "require_ref": True,
  "qa_focus": qa or [
    "host-alone: no regression (B hosts alone ~4s, no pre-guest 176/48, no Eject).",
    "fast-fresh: A joins, single 52, B 40/112, A 40/268, B 40/268, no 48/0113 close, no Eject; inspect new markers in trace.",
    "20s keepalive belongs to task-5; not a criterion for this round.",
    "Fallback: previous signed shells in build-*-azahar-<older>/; Documents are preserved."
  ],
}
(task / 'expect.json').write_text(json.dumps(exp, ensure_ascii=False, indent=2) + chr(10))
print('expect generated: round=%s mode=%s titles=%d new=%d retained=%d gone=%d literals=%d' % (round_id, mode, len(exp['titles']), len(new), len(retained), len(gone), len(literals)))
PY
  EXPECT_FILE="$TASK_DIR/expect.json"
fi
if [[ "$EXPECT_FILE" != "$TASK_DIR/expect.json" ]]; then cp "$EXPECT_FILE" "$TASK_DIR/expect.json"; fi

# ---- T1 reference check (durable gpu strict-apply ref under $T1_REFS_ROOT)
T1_REF_STATUS="unavailable"
if [[ "$NO_T1_REF" != 1 ]]; then
  if [[ -z "$T1_REF_DIR" ]]; then
    # Durable refs live under $T1_REFS_ROOT (default toolchain/mac/t1-refs); the old
    # /mnt/data/tmp/uds-* scratch paths are gone. Prefer an exact label ref
    # (uds-<round>-ref) or group ref (uds-<group>-ref); otherwise scan versioned
    # group refs (uds-<group>-*-ref) and pick the tree matching the expected T1
    # (e.g. round 0015-066b1 -> uds-0015-066-ref; 0.6.5's uds-0013-065-ref and 0.6.3's uds-0013-063-ref remain
    # on disk but does not match the new T1_13). An
    # explicit --t1-ref-dir always wins and is verified strictly below.
    _T1_CANDS=()
    for _c in "$T1_REFS_ROOT/uds-$ROUND-ref" "$T1_REFS_ROOT/uds-$ROUND_NUM-ref"; do
      [[ -d "$_c/.git" ]] && _T1_CANDS+=("$_c")
    done
    for _c in "$T1_REFS_ROOT"/uds-"$ROUND_NUM"-*-ref; do
      [[ -d "$_c/.git" ]] || continue
      _dup=0
      if [[ "${#_T1_CANDS[@]}" -gt 0 ]]; then
        for _e in "${_T1_CANDS[@]}"; do [[ "$_e" == "$_c" ]] && _dup=1; done
      fi
      [[ "$_dup" == 1 ]] || _T1_CANDS+=("$_c")
    done
    if [[ "${#_T1_CANDS[@]}" -gt 0 ]]; then
      if [[ -n "$T1" ]]; then
        for _c in "${_T1_CANDS[@]}"; do
          if [[ "$(compute_t1_ref "$_c" 2>/dev/null || true)" == "$T1" ]]; then T1_REF_DIR="$_c"; break; fi
        done
      else
        T1_REF_DIR="${_T1_CANDS[0]}"
      fi
    fi
    if [[ -z "$T1_REF_DIR" ]]; then
      warn "T1 reference work tree not found for round $ROUND${T1:+ (T1=$T1)} under $T1_REFS_ROOT; pass --t1-ref-dir DIR; T1 not independently materialized (strict log + uds blob check still enforced)"
    fi
  fi
  if [[ -n "$T1_REF_DIR" && -d "$T1_REF_DIR/.git" ]]; then
    REF_T1=$(compute_t1_ref "$T1_REF_DIR" 2>/dev/null || true)
    if [[ -z "$T1" && -n "$REF_T1" ]]; then
      warn "T1_$ROW missing in GROUPS.md/--t1; adopting reference tree T1=$REF_T1"
      T1="$REF_T1"
    fi
    if [[ -n "$T1" && "$REF_T1" == "$T1" ]]; then
      T1_REF_STATUS="ok($REF_T1)"; say "T1 reference verified from $T1_REF_DIR: $REF_T1"
    else
      die "T1 reference mismatch: $T1_REF_DIR tree=$REF_T1 expected=$T1"
    fi
  elif [[ -n "$T1_REF_DIR" ]]; then
    warn "T1 reference work tree not found ($T1_REF_DIR); T1 not independently materialized (strict log + uds blob check still enforced)"
  fi
fi
echo "T1_REF_STATUS=$T1_REF_STATUS" >> "$KV_FILE"

# ---- evidence dir handling
if [[ -d "$EVID_DIR" ]]; then
  if [[ "$DRY_RUN" == 1 ]]; then
    warn "evidence dir already exists: $EVID_DIR (dry-run continues; build needs --force)"
  elif [[ "$FORCE" == 1 ]]; then
    BAK="$EVID_DIR.bak-$(date -u +%Y%m%d-%H%M%S)"
    mv "$EVID_DIR" "$BAK"; say "existing evidence moved to $BAK"
  else
    die "evidence dir already exists: $EVID_DIR (use --force or --evidence-dir)"
  fi
fi

# ---- tool checks
for t in ssh scp socat python3 tar git openssl ss; do command -v "$t" >/dev/null 2>&1 || die "missing host tool: $t"; done
[[ -r "$SSH_KEY" ]] || die "VM SSH key not readable: $SSH_KEY"
[[ -f "$BOOT_SCRIPT" ]] || die "VM boot script missing: $BOOT_SCRIPT"
if [[ -n "${AZAHAR_PLUMESIGN:-}" && "$SKIP_SIGN" != 1 && ! -x "$PLUMESIGN" ]]; then
  die "AZAHAR_PLUMESIGN is not executable: $PLUMESIGN"
fi
if [[ "$SKIP_SIGN" != 1 && "$DRY_RUN" != 1 ]]; then
  [[ -x "$PLUMESIGN" ]] || die "plumesign missing/not executable: $PLUMESIGN (set AZAHAR_PLUMESIGN or stage the main-repo vendor binary)"
fi
for f in "$VERIFY_PY" "$VM_STAGE_SH"; do [[ -f "$f" ]] || die "missing tool: $f"; done

# ---- plan print
QEMU_NOW=$(vm_qemu_pids); [[ -n "$QEMU_NOW" ]] && QEMU_NOW="running" || QEMU_NOW="none"
SSH_NOW=$(vm_ssh_ok && echo ready || echo down)
say "round=$ROUND mode=$MODE base=$BASE patch=$PATCH_REL"
say "identity bundle_id=$BUNDLE_ID application_identifier=$APP_IDENTIFIER override=$BUNDLE_OVERRIDE"
say "patch_sha=$PATCH_SHA total_groups=$TOTAL t1=${T1:-unknown} after_prefix=${AFTER_PREFIX:-none}"
say "titles=$TITLES ($TITLE_COUNT pack(s)) evidence=$EVID_DIR ref_root=$REF_ROOT task=$TASK_DIR"
say "T1 reference: $T1_REF_STATUS"
say "vm_root=$VM_ROOT main_repo=$MAIN_REPO_ROOT"
if [[ -x "$PLUMESIGN" ]]; then _ps_state="executable"; else _ps_state="missing"; fi
say "plumesign=$PLUMESIGN ($_ps_state)"
say "VM state: qemu=$QEMU_NOW ssh=$SSH_NOW"
if [[ "$DRY_RUN" == 1 ]]; then
  say "PLAN_OK (dry-run: VM untouched, nothing signed)"
  echo "PLAN_OK round=$ROUND mode=$MODE base=$BASE evidence=$EVID_DIR"
  exit 0
fi

# ------------------------------------------------------------------ pipeline
EVID="$EVID_DIR"
mkdir -p "$EVID" "$STAGE_DIR"

CURRENT_STAGE="boot-vm"
vm_ensure_ready

CURRENT_STAGE="bundle"
say "creating source bundle at $BASE"
git_repo branch -f "ldn$ROUND-sync" "$BASE" >/dev/null
git_repo bundle create "$TASK_DIR/ldn$ROUND.bundle" "ldn$ROUND-sync" > "$TASK_DIR/bundle.log" 2>&1
git_repo bundle verify "$TASK_DIR/ldn$ROUND.bundle" >/dev/null 2>&1 || die "bundle verify failed"
ssh_vm "mkdir -p ~/task$ROUND ~/task$ROUND/out"
scp_to_vm "$TASK_DIR/ldn$ROUND.bundle" "$VM_HOST:~/ldn$ROUND.bundle"
scp_to_vm "$VM_STAGE_SH" "$VM_HOST:~/task$ROUND/"

CURRENT_STAGE="filter-catalog"
scp_to_vm "$VM_HOST:~/task65-assets/GameCatalog.json" "$TASK_DIR/source-5game-catalog.json"
python3 - "$TASK_DIR/source-5game-catalog.json" "$TASK_DIR/GameCatalog.json" "$TITLES" <<'PY'
import json, sys, hashlib
src = json.load(open(sys.argv[1], encoding='utf-8'))
want = sys.argv[3].split(',')
games = {g.get('titleID'): g for g in src.get('games', [])}
missing = [t for t in want if t not in games]
if missing:
    sys.stderr.write('missing selected titles in source catalog: %r' % missing + chr(10)); sys.exit(1)
if src.get('schemaVersion') != 2:
    sys.stderr.write('source catalog schemaVersion != 2' + chr(10)); sys.exit(1)
out = {'schemaVersion': 2, 'games': [games[t] for t in want]}
text = json.dumps(out, ensure_ascii=False, separators=(',', ':'))
open(sys.argv[2], 'w', encoding='utf-8').write(text)
print('filtered catalog: games=%d titles=%s sha256=%s' % (len(want), ','.join(want), hashlib.sha256(text.encode('utf-8')).hexdigest()))
PY
CATALOG_SHA=$(sha256_file "$TASK_DIR/GameCatalog.json")
CATALOG_SOURCE_SHA=$(sha256_file "$TASK_DIR/source-5game-catalog.json")
python3 - "$TASK_DIR/expect.json" "$CATALOG_SHA" "$CATALOG_SOURCE_SHA" "$BUNDLE_ID" "$APP_IDENTIFIER" "$BUNDLE_OVERRIDE" <<'PY'
import json, sys
p = sys.argv[1]
e = json.load(open(p, encoding='utf-8'))
e['catalog_sha256'] = sys.argv[2]
e['source_5game_catalog_sha256'] = sys.argv[3]
if sys.argv[6] == '1' or e.get('bundle_id') or e.get('application_identifier'):
    e['bundle_id'] = sys.argv[4]
    e['application_identifier'] = sys.argv[5]
open(p, 'w', encoding='utf-8').write(json.dumps(e, ensure_ascii=False, indent=2) + chr(10))
PY
scp_to_vm "$TASK_DIR/GameCatalog.json" "$VM_HOST:~/task$ROUND/GameCatalog.json"
cp "$TASK_DIR/GameCatalog.json" "$EVID/GameCatalog.json"
cp "$TASK_DIR/expect.json" "$EVID/expect.json"
cp "$VERIFY_PY" "$EVID/verify_uds_ipa.py"

CURRENT_STAGE="vm-build"
say "running VM stage (clean reset -> strict lib -> diag app -> package)..."
set +e
ssh_vm "bash ~/task$ROUND/vm-round-stage.sh --round $ROUND --base $BASE --version $VERSION --total $TOTAL --patch-sha $PATCH_SHA --patch-after-prefix "${AFTER_PREFIX:-none}" --label $LABEL --bundle-id $BUNDLE_ID --task-dir ~/task$ROUND --out-dir ~/task$ROUND/out --ipa-name $IPA_BASE --catalog-file ~/task$ROUND/GameCatalog.json --payload-titles $TITLES" 2>&1 | tee "$TASK_DIR/vm-stage.log"
VM_STAGE_RC=${PIPESTATUS[0]}
set -e
if [[ "$VM_STAGE_RC" -ne 0 ]]; then die "VM stage failed (exit $VM_STAGE_RC); see $TASK_DIR/vm-stage.log"; fi
grep '^KV ' "$TASK_DIR/vm-stage.log" | sed 's/^KV //' > "$KV_FILE"
echo "T1_REF_STATUS=$T1_REF_STATUS" >> "$KV_FILE"
grep -q '^STAGE=DONE$' "$KV_FILE" || die "VM stage did not reach DONE"
for k in STRICT_LINE LIB_BYTES LIB_SHA256 UNSIGNED_IPA UNSIGNED_BYTES UNSIGNED_SHA256; do
  [[ -n "$(kv_get "$k")" ]] || die "VM stage missing KV $k"
done
say "VM stage done: $(kv_get STRICT_LINE); lib=$(kv_get LIB_BYTES) B $(kv_get LIB_SHA256)"

CURRENT_STAGE="transfer"
say "transferring unsigned IPA + logs to evidence dir"
scp_to_vm "$VM_HOST:~/task$ROUND/out/$UNSIGNED_NAME" "$VM_HOST:~/task$ROUND/out/manifest.json" \
  "$VM_HOST:~/task$ROUND/$ROUND-zakuro-build.log" "$VM_HOST:~/task$ROUND/$ROUND-diag-build.log" \
  "$VM_HOST:~/task$ROUND/$ROUND-package.log" "$VM_HOST:~/task$ROUND/source-hashes.txt" "$EVID/"
mv "$EVID/source-hashes.txt" "$EVID/pack-source-hashes.txt"
cp "$TASK_DIR/vm-stage.log" "$EVID/vm-stage.log"
git_repo archive "$BASE" LICENSE NOTICE THIRD_PARTY.md THIRD_PARTY_LICENSES.md licenses | tar -x -C "$EVID"
[[ -f "$EVID/$UNSIGNED_NAME" ]] || die "unsigned IPA missing after transfer"

CURRENT_STAGE="precheck"
say "pre-sign verification (unsigned IPA: assets/catalog/strings/Info/GPL)..."
set +e
python3 "$VERIFY_PY" --round "$ROUND" --version "$VERSION" --expect "$EVID/expect.json" --evidence-dir "$EVID" --ref-root "$REF_ROOT" --phase pre-sign "${VERIFY_ID_ARGS[@]}" > "$TASK_DIR/precheck.log" 2>&1
PRECHECK_RC=$?
set -e
if [[ "$PRECHECK_RC" -ne 0 ]]; then
  tail -30 "$TASK_DIR/precheck.log" >&2
  cp "$TASK_DIR/precheck.log" "$EVID/verify-precheck.txt" 2>/dev/null || true
  die "pre-sign verification failed; NOT signing (see $EVID/verify-precheck.txt)"
fi
grep -q 'VERIFY_PRECHECK_OK True' "$TASK_DIR/precheck.log" || die "precheck did not report True"
say "pre-sign verification OK"

if [[ "$SKIP_SIGN" == 1 ]]; then
  say "--skip-sign set: stopping after unsigned IPA + precheck"
  echo "SKIP_SIGN=1" >> "$KV_FILE"; SKIP_SIGN_FINAL=1
else
  CURRENT_STAGE="sign"
  say "signing with plumesign (custom id $BUNDLE_ID; TMPDIR=$STAGE_DIR)..."
  rm -rf "$STAGE_DIR"; mkdir -p "$STAGE_DIR"
  set +e
  ( ulimit -c 0; export TMPDIR="$STAGE_DIR"; timeout 300 "$PLUMESIGN" sign --package "$EVID/$UNSIGNED_NAME" --apple-id --custom-identifier "$BUNDLE_ID" -o "$EVID/$SIGNED_NAME" ) > "$EVID/sign.log" 2>&1
  SIGN_RC=$?
  set -e
  if [[ "$SIGN_RC" -ne 0 ]]; then
    tail -c 1500 "$EVID/sign.log" | tr -d '\000' | tail -12 >&2 || true
    die "plumesign failed (exit $SIGN_RC); see $EVID/sign.log"
  fi
  grep -q 'Saved signed package to:' "$EVID/sign.log" || die "plumesign log has no 'Saved signed package'"
  [[ -f "$EVID/$SIGNED_NAME" ]] || die "signed IPA missing after sign"
  rm -rf "$STAGE_DIR"
  SIGNED_BYTES=$(stat -c%s "$EVID/$SIGNED_NAME")
  SIGNED_SHA=$(sha256_file "$EVID/$SIGNED_NAME")
  echo "SIGNED_IPA=$EVID/$SIGNED_NAME" >> "$KV_FILE"
  echo "SIGNED_BYTES=$SIGNED_BYTES" >> "$KV_FILE"
  echo "SIGNED_SHA256=$SIGNED_SHA" >> "$KV_FILE"
  say "signed: $SIGNED_BYTES B $SIGNED_SHA"

  CURRENT_STAGE="verify"
  say "full verification (unsigned source assets + nested signing + GPL + strings + profile)..."
  set +e
  python3 "$VERIFY_PY" --round "$ROUND" --version "$VERSION" --expect "$EVID/expect.json" --evidence-dir "$EVID" --ref-root "$REF_ROOT" "${VERIFY_ID_ARGS[@]}" > "$TASK_DIR/verify.log" 2>&1
  VERIFY_RC=$?
  set -e
  if [[ "$VERIFY_RC" -ne 0 ]]; then
    tail -30 "$TASK_DIR/verify.log" >&2
    cp "$TASK_DIR/verify.log" "$EVID/verify-uds.txt" 2>/dev/null || true
    die "full verification failed (see $EVID/verify-uds.txt); do NOT deliver"
  fi
  grep -q 'VERIFY_OK True' "$TASK_DIR/verify.log" || die "verify did not report VERIFY_OK True"
  say "verification OK (VERIFY_OK True)"
fi

CURRENT_STAGE="shutdown-vm"
if [[ "$KEEP_VM" == 1 ]]; then
  say "--keep-vm set: leaving VM running"
  echo "VM_STATE=kept" >> "$KV_FILE"
else
  shutdown_vm_and_record || die "VM shutdown verification failed"
  echo "VM_STATE=shutdown" >> "$KV_FILE"
fi

CURRENT_STAGE="evidence"
cp "$SCRIPT_DIR/render_evidence.py" "$EVID/render_evidence.py"
python3 "$SCRIPT_DIR/render_evidence.py" "$EVID" "$TASK_DIR" || die "render evidence failed"

CURRENT_STAGE="done"
{
  echo "ROUND=$ROUND"
  echo "MODE=$MODE"
  echo "BASE=$BASE"
  echo "VERSION=$VERSION"
  echo "BUNDLE_ID=$BUNDLE_ID"
  echo "APPLICATION_IDENTIFIER=$APP_IDENTIFIER"
  echo "REF_ROOT=$REF_ROOT"
  echo "PATCH=$PATCH_REL"
  echo "PATCH_SHA256=$PATCH_SHA"
  echo "TOTAL_GROUPS=$TOTAL"
  echo "T1=$T1"
  echo "T1_REF_STATUS=$T1_REF_STATUS"
  echo "STRICT_LINE=$(kv_get STRICT_LINE)"
  echo "LIB_BYTES=$(kv_get LIB_BYTES)"
  echo "LIB_SHA256=$(kv_get LIB_SHA256)"
  echo "UNSIGNED_IPA=$EVID/$UNSIGNED_NAME"
  echo "UNSIGNED_BYTES=$(kv_get UNSIGNED_BYTES)"
  echo "UNSIGNED_SHA256=$(kv_get UNSIGNED_SHA256)"
  if [[ "$SKIP_SIGN_FINAL" != 1 ]]; then
    echo "SIGNED_IPA=$EVID/$SIGNED_NAME"
    echo "SIGNED_BYTES=$(kv_get SIGNED_BYTES)"
    echo "SIGNED_SHA256=$(kv_get SIGNED_SHA256)"
    echo "VERIFY=$(grep -c 'VERIFY_OK True' "$EVID/verify-uds.txt" || true)"
    echo "PROFILE_EXPIRATION_UTC=$(awk -F': ' '/^expiration_date_utc:/{print $2}' "$EVID/profile-summary.txt" 2>/dev/null || true)"
    echo "PROFILE_DEVICE_COUNT=$(awk -F': ' '/^device_count:/{print $2}' "$EVID/profile-summary.txt" 2>/dev/null || true)"
  else
    echo "UNSIGNED_ONLY=1"
  fi
  echo "EVIDENCE_DIR=$EVID"
  echo "README=$EVID/README.md"
} | tee "$TASK_DIR/summary.txt"

say "DONE round=$ROUND mode=$MODE evidence=$EVID"
