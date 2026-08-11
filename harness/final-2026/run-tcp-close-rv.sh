#!/usr/bin/env bash
# Run the TCP close/EOF reproducer on RISC-V64 QEMU.
#
# Prerequisites (run on cslab, in contest container):
#   1. Cross-compile the reproducer:
#        riscv64-linux-gnu-gcc -static -O2 -Wall -Wextra -Werror \
#            -o /artifacts/tcp-close-test-rv \
#            harness/final-2026/tcp-close-test.c
#   2. Create disposable image with debugfs:
#        cp /path/to/sdcard-rv-pub.img /tmp/tcp-close-test-rv.img
#        debugfs -w -f harness/final-2026/install-tcp-close.debugfs \
#            /tmp/tcp-close-test-rv.img
#   3. Ensure /workspace and /artifacts paths exist on the host where
#      debugfs runs (workspace = repo root, artifacts = build output dir).
#
# Usage:
#   SMP=1 bash harness/final-2026/run-tcp-close-rv.sh
#   SMP=8 bash harness/final-2026/run-tcp-close-rv.sh
#
# Environment:
#   KERNEL        path to kernel-rv (default: ./kernel-rv)
#   TEST_IMAGE    disposable image with tcp-close-test injected
#   QEMU_BIN      QEMU binary (default: qemu-system-riscv64)
#   SMP           vCPU count (default: 1)
#   MEM           guest RAM (default: 1G)
#   TIMEOUT_SECONDS (default: 120)
#   LOG_FILE      if set, save output to this file (otherwise temp)

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
KERNEL="${KERNEL:-${ROOT_DIR}/kernel-rv}"
TEST_IMAGE="${TEST_IMAGE:?set TEST_IMAGE to disposable image with tcp-close-test injected}"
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

echo "=== TCP close/EOF reproducer (RV64) ==="
echo "KERNEL=$KERNEL"
echo "IMAGE=$TEST_IMAGE"
echo "SMP=$SMP MEM=$MEM"
echo "QEMU=$QEMU_BIN"
echo

# RISC-V QEMU uses virt machine with MMIO-based virtio devices
# (matching the official harness shape from run-official-final.sh).
set +e
timeout "$TIMEOUT_SECONDS" "$QEMU_BIN" \
    -machine virt \
    -kernel "$KERNEL" \
    -m "$MEM" \
    -nographic \
    -smp "$SMP" \
    -bios default \
    -snapshot \
    -drive "file=$TEST_IMAGE,if=none,format=raw,id=x0" \
    -device virtio-blk-device,drive=x0,bus=virtio-mmio-bus.0 \
    -no-reboot \
    -device virtio-net-device,netdev=net \
    -netdev user,id=net \
    -rtc base=utc 2>&1 | tee "$OUTPUT_FILE"
qemu_status=${PIPESTATUS[0]}
set -e

echo
echo "QEMU exit status: $qemu_status"

if [ "$qemu_status" -ne 0 ]; then
    echo "FAIL: QEMU exited with status $qemu_status" >&2
    exit 1
fi

normalized="$(mktemp)"
# shellcheck disable=SC2064
trap 'rm -f "$normalized"; cleanup' EXIT
tr -d '\r' < "$OUTPUT_FILE" > "$normalized"

declare -a required=(
    "TCP_TEST two-chunk PASS"
    "TCP_TEST nonblock-eagain PASS"
    "TCP_TEST nonblock-eof PASS"
)

all_ok=true
for marker in "${required[@]}"; do
    if grep -Fq "$marker" "$normalized"; then
        echo "  OK: $marker"
    else
        echo "  FAIL: missing '$marker'" >&2
        all_ok=false
    fi
done

# Require normal shutdown.  The testcode script is injected as
# buildstorm_testcode.sh and uses marker group "buildstorm", so
# the watchdog finish line must reference that group.
if grep -Eq 'initproc watchdog: group buildstorm finished .*\(exited, code 0\)' "$normalized"; then
    echo "  OK: normal shutdown"
else
    echo "  FAIL: missing normal shutdown marker for group buildstorm" >&2
    # Show what finish lines exist for debugging
    echo "  DEBUG: all watchdog finish lines in transcript:" >&2
    grep -E 'initproc watchdog: group .* finished' "$normalized" >&2 || true
    all_ok=false
fi

if [ "$all_ok" = true ]; then
    echo
    echo "PASS: all TCP close/EOF tests passed on RV64 (smp=$SMP)"
    exit 0
else
    echo
    echo "FAIL: one or more TCP close/EOF tests failed on RV64 (smp=$SMP)" >&2
    exit 1
fi
