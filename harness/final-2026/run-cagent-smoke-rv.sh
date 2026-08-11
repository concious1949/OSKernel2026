#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
KERNEL="${KERNEL:-${ROOT_DIR}/kernel-rv}"
TEST_IMAGE="${TEST_IMAGE:?set TEST_IMAGE to the disposable smoke image}"
QEMU_BIN="${QEMU_BIN:-qemu-system-riscv64}"
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-180}"
MEMORY="${MEMORY:-8G}"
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

for name in factorial date cpu kernel network fs-create fs-readwrite fs-directory fs-usage fs-search; do
    grep -Fq "CAGENT_SMOKE name=$name " "$normalized" || {
        echo "FAIL: missing CAgent smoke result for $name" >&2
        exit 1
    }
done

grep -Fq 'CAGENT_SMOKE name=cpu value=8' "$normalized" || {
    echo 'FAIL: CAgent CPU smoke did not observe all eight CPUs' >&2
    exit 1
}

grep -Eq 'initproc watchdog: group cagent-glibc finished .*\(exited, code 0\)' "$normalized" || {
    echo 'FAIL: CAgent smoke script did not exit successfully' >&2
    exit 1
}

echo 'PASS: all ten public-contract CAgent smoke cases completed'
