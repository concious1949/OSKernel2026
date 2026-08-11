#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
KERNEL="${KERNEL:-${ROOT_DIR}/kernel-la}"
TEST_IMAGE="${TEST_IMAGE:?set TEST_IMAGE to the disposable repro image}"
QEMU_BIN="${QEMU_BIN:-qemu-system-loongarch64}"
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-180}"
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
    -kernel "$KERNEL" \
    -m 1G \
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

if [ "$qemu_status" -ne 0 ]; then
    echo "FAIL: QEMU exited with status $qemu_status" >&2
    exit 1
fi

normalized="$(mktemp)"
trap 'rm -f "$normalized"; cleanup' EXIT
tr -d '\r' < "$OUTPUT_FILE" > "$normalized"

grep -Fq 'FP_CONTEXT status=OK workers=24 failures=0' "$normalized" || {
    echo 'FAIL: LoongArch user FP state was corrupted across scheduling' >&2
    exit 1
}

grep -Eq 'initproc watchdog: group buildstorm finished .*\(exited, code 0\)' "$normalized" || {
    echo 'FAIL: FP context repro did not exit successfully' >&2
    exit 1
}

echo 'PASS: LoongArch user FP context survives migration and preemption'
