#!/usr/bin/env bash
# Run pipe red tests on LoongArch64 QEMU.
#
# Prerequisites (run on cslab, in contest container):
#   1. Cross-compile:
#        loongarch64-linux-gnu-gcc -static -O2 -Wall -Wextra -Werror \
#            -o /artifacts/pipe-red-test-la \
#            harness/final-2026/pipe-red-test.c
#   2. Create disposable image with debugfs:
#        cp /path/to/sdcard-la-pub.img /tmp/pipe-red-test-la.img
#        debugfs -w -f harness/final-2026/install-pipe-red.debugfs \
#            /tmp/pipe-red-test-la.img
#
# Usage:
#   SMP=1 bash harness/final-2026/run-pipe-red-la.sh
#   SMP=8 MEM=8G bash harness/final-2026/run-pipe-red-la.sh
#
# Environment:
#   KERNEL        path to kernel-la (default: ./kernel-la)
#   TEST_IMAGE    disposable image with test injected
#   QEMU_BIN      QEMU binary (default: qemu-system-loongarch64)
#   SMP           vCPU count (default: 1)
#   MEM           guest RAM (default: 1G)
#   TIMEOUT_SECONDS (default: 120)
#   LOG_FILE      if set, save output to this file (otherwise temp)

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
KERNEL="${KERNEL:-${ROOT_DIR}/kernel-la}"
TEST_IMAGE="${TEST_IMAGE:?set TEST_IMAGE to disposable image with pipe-red tests injected}"
QEMU_BIN="${QEMU_BIN:-qemu-system-loongarch64}"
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

echo "=== Pipe red test (LA64) ==="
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
    -snapshot \
    -drive "file=$TEST_IMAGE,if=none,format=raw,id=x0" \
    -device virtio-blk-pci,drive=x0 \
    -no-reboot \
    -device virtio-net-pci,netdev=net0 \
    -netdev user,id=net0 \
    -rtc base=utc 2>&1 | tee "$OUTPUT_FILE"
qemu_status=${PIPESTATUS[0]}
set -e

echo
echo "QEMU exit status: $qemu_status"

normalized="$(mktemp)"
trap 'rm -f "$normalized"; cleanup' EXIT
tr -d '\r' < "$OUTPUT_FILE" > "$normalized"

# Check for PASS/FAIL markers from the test matrix
pass_count=$(grep -c "^PASS " "$normalized" 2>/dev/null || echo 0)
fail_count=$(grep -c "^FAIL " "$normalized" 2>/dev/null || echo 0)
echo "Shell matrix: $pass_count PASS, $fail_count FAIL"

# Check for C test results
c_pass=$(grep -c "^PASS: " "$normalized" 2>/dev/null || echo 0)
c_fail=$(grep -c "^FAIL: " "$normalized" 2>/dev/null || echo 0)
c_timeout=$(grep -c "^TIMEOUT: " "$normalized" 2>/dev/null || echo 0)
echo "C tests: $c_pass PASS, $c_fail FAIL, $c_timeout TIMEOUT"

# Check for normal shutdown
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
    echo "PASS: all pipe red tests passed on LA64 (smp=$SMP)"
    exit 0
else
    echo
    echo "FAIL: pipe red tests failed on LA64 (smp=$SMP)" >&2
    exit 1
fi
