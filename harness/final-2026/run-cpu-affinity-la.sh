#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
KERNEL="${KERNEL:-${ROOT_DIR}/kernel-la}"
TEST_IMAGE="${TEST_IMAGE:?set TEST_IMAGE to the disposable repro image}"
QEMU_BIN="${QEMU_BIN:-qemu-system-loongarch64}"
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-120}"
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
    -smp 8 \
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

grep -Fq 'CPU_AFFINITY status=OK cpus=8 raw_bytes=8 mask=0xff cpuinfo=8' "$normalized" || {
    echo 'FAIL: LoongArch CPU topology and affinity disagree with -smp 8' >&2
    exit 1
}

grep -Eq 'initproc watchdog: group buildstorm finished .*\(exited, code 0\)' "$normalized" || {
    echo 'FAIL: CPU affinity repro did not exit successfully' >&2
    exit 1
}

echo 'PASS: LoongArch reports all eight online CPUs consistently'
