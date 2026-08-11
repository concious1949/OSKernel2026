#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
KERNEL="${KERNEL:-${ROOT_DIR}/kernel-rv}"
TEST_IMAGE="${TEST_IMAGE:?set TEST_IMAGE to the disposable EXT4 repro image}"
QEMU_BIN="${QEMU_BIN:-qemu-system-riscv64}"
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-90}"
MEMORY="${MEMORY:-1G}"
SMP="${SMP:-8}"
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

set +e
timeout "$TIMEOUT_SECONDS" "$QEMU_BIN" \
    -machine virt \
    -kernel "$KERNEL" \
    -m "$MEMORY" \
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

if [ "$qemu_status" -ne 0 ]; then
    echo "FAIL: QEMU exited with status $qemu_status" >&2
    exit 1
fi

normalized="$(mktemp)"
trap 'rm -f "$normalized"; cleanup' EXIT
tr -d '\r' < "$OUTPUT_FILE" > "$normalized"

grep -Fq 'EXT4_LOCK_REPRO result=PASS' "$normalized" || {
    echo 'FAIL: nested EXT4 readlink path did not complete' >&2
    exit 1
}

grep -Eq 'initproc watchdog: group ext4-lock finished .*\(exited, code 0\)' "$normalized" || {
    echo 'FAIL: EXT4 lock repro did not exit successfully' >&2
    exit 1
}

echo 'PASS: nested EXT4 lock paths completed on RISC-V'
