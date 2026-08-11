#!/usr/bin/env bash
# Run pipe red tests on RISC-V64 QEMU.
#
# Prerequisites: same as run-pipe-red-la.sh, but cross-compile for RV64.
#
# Usage:
#   SMP=1 bash harness/final-2026/run-pipe-red-rv.sh
#   SMP=8 MEM=8G bash harness/final-2026/run-pipe-red-rv.sh

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
KERNEL="${KERNEL:-${ROOT_DIR}/kernel-rv}"
TEST_IMAGE="${TEST_IMAGE:?set TEST_IMAGE to disposable image with pipe-red tests injected}"
QEMU_BIN="${QEMU_BIN:-qemu-system-riscv64}"
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-120}"
SMP="${SMP:-1}"
MEM="${MEM:-1G}"
OUTPUT_FILE="${LOG_FILE:-$(mktemp)}"
REMOVE_OUTPUT=false

if [ -z "${LOG_FILE:-}" ]; then
    REMOVE_OUTPUT=true
fi

cleanup() {
    if [ "$REMOVE_OUTPUT" = true ]; then
        rm -f "$OUTPUT_FILE"
    fi
}
trap cleanup EXIT

echo "=== Pipe red test (RV64) ==="
echo "KERNEL=$KERNEL"
echo "IMAGE=$TEST_IMAGE"
echo "SMP=$SMP MEM=$MEM"
echo "QEMU=$QEMU_BIN"
echo

set +e
timeout "$TIMEOUT_SECONDS" "$QEMU_BIN" \
    -kernel "$KERNEL" \
    -m "$MEM" \
    -nographic \
    -smp "$SMP" \
    -machine virt -bios default \
    -snapshot \
    -drive "file=$TEST_IMAGE,if=none,format=raw,id=x0" \
    -device virtio-blk-device,drive=x0 \
    -no-reboot \
    -device virtio-net-device,netdev=net0 \
    -netdev user,id=net0 \
    -rtc base=utc 2>&1 | tee "$OUTPUT_FILE"
qemu_status=${PIPESTATUS[0]}
set -e

echo
echo "QEMU exit status: $qemu_status"

normalized="$(mktemp)"
trap 'rm -f "$normalized"; cleanup' EXIT
tr -d '\r' < "$OUTPUT_FILE" > "$normalized"

pass_count=$(grep -c "^PASS " "$normalized" 2>/dev/null || echo 0)
fail_count=$(grep -c "^FAIL " "$normalized" 2>/dev/null || echo 0)
echo "Shell matrix: $pass_count PASS, $fail_count FAIL"

c_pass=$(grep -c "^PASS: " "$normalized" 2>/dev/null || echo 0)
c_fail=$(grep -c "^FAIL: " "$normalized" 2>/dev/null || echo 0)
c_timeout=$(grep -c "^TIMEOUT: " "$normalized" 2>/dev/null || echo 0)
echo "C tests: $c_pass PASS, $c_fail FAIL, $c_timeout TIMEOUT"

all_ok=true
if [ "$fail_count" -gt 0 ] || [ "$c_fail" -gt 0 ] || [ "$c_timeout" -gt 0 ]; then
    all_ok=false
fi

if [ "$qemu_status" -ne 0 ]; then
    echo "FAIL: QEMU exited with status $qemu_status" >&2
    all_ok=false
fi

if grep -Eq 'initproc watchdog: group buildstorm finished .*\(exited, code 0\)' "$normalized"; then
    echo "  OK: normal shutdown"
else
    echo "  FAIL: missing normal shutdown marker" >&2
    grep -E 'initproc watchdog: group .* finished' "$normalized" >&2 || true
    all_ok=false
fi

if [ "$all_ok" = true ]; then
    echo
    echo "PASS: all pipe red tests passed on RV64 (smp=$SMP)"
    exit 0
else
    echo
    echo "FAIL: pipe red tests failed on RV64 (smp=$SMP)" >&2
    exit 1
fi
