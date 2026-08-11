#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
ARCH="${ARCH:?set ARCH to rv or la}"
TEST_IMAGE="${TEST_IMAGE:?set TEST_IMAGE to an unmodified official preliminary image}"
LOG_FILE="${LOG_FILE:?set LOG_FILE to a persistent evidence path}"
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-7200}"
MEMORY="${MEMORY:-8G}"
SMP="${SMP:-1}"

case "$ARCH" in
    rv)
        KERNEL="${KERNEL:-$ROOT_DIR/kernel-rv}"
        QEMU_BIN="${QEMU_BIN:-qemu-system-riscv64}"
        qemu_args=(
            -machine virt
            -kernel "$KERNEL"
            -m "$MEMORY"
            -nographic
            -smp "$SMP"
            -bios default
            -snapshot
            -drive "file=$TEST_IMAGE,if=none,format=raw,id=x0"
            -device virtio-blk-device,drive=x0,bus=virtio-mmio-bus.0
            -no-reboot
            -device virtio-net-device,netdev=net
            -netdev user,id=net
            -rtc base=utc
        )
        ;;
    la)
        KERNEL="${KERNEL:-$ROOT_DIR/kernel-la}"
        QEMU_BIN="${QEMU_BIN:-qemu-system-loongarch64}"
        qemu_args=(
            -kernel "$KERNEL"
            -m "$MEMORY"
            -nographic
            -smp "$SMP"
            -snapshot
            -drive "file=$TEST_IMAGE,if=none,format=raw,id=x0"
            -device virtio-blk-pci,drive=x0
            -no-reboot
            -device virtio-net-pci,netdev=net0
            -netdev user,id=net0
            -rtc base=utc
        )
        ;;
    *)
        echo "FAIL: ARCH must be rv or la, got $ARCH" >&2
        exit 2
        ;;
esac

test -x "$QEMU_BIN" || {
    echo "FAIL: QEMU executable not found: $QEMU_BIN" >&2
    exit 2
}
test -f "$KERNEL" || {
    echo "FAIL: kernel not found: $KERNEL" >&2
    exit 2
}
test -f "$TEST_IMAGE" || {
    echo "FAIL: test image not found: $TEST_IMAGE" >&2
    exit 2
}

mkdir -p "$(dirname "$LOG_FILE")"

qemu_version="$($QEMU_BIN --version | sed -n '1p')"
if [[ "$qemu_version" != *"9.2.1"* ]]; then
    echo "FAIL: expected QEMU 9.2.1, got: $qemu_version" >&2
    exit 2
fi

{
    printf 'PRELIMINARY_RUN arch=%s qemu=%q kernel=%q image=%q memory=%s smp=%s timeout=%s\n' \
        "$ARCH" "$QEMU_BIN" "$KERNEL" "$TEST_IMAGE" "$MEMORY" "$SMP" "$TIMEOUT_SECONDS"
    printf 'PRELIMINARY_QEMU_VERSION=%s\n' "$qemu_version"
    printf 'PRELIMINARY_QEMU_COMMAND='
    printf ' %q' "$QEMU_BIN" "${qemu_args[@]}"
    printf '\n'
} | tee "$LOG_FILE"

set +e
timeout "$TIMEOUT_SECONDS" "$QEMU_BIN" "${qemu_args[@]}" 2>&1 | tee -a "$LOG_FILE"
qemu_status=${PIPESTATUS[0]}
set -e

printf 'PRELIMINARY_QEMU_STATUS=%s\n' "$qemu_status" | tee -a "$LOG_FILE"
if [[ "$qemu_status" -ne 0 ]]; then
    echo "FAIL: preliminary compatibility QEMU exited with status $qemu_status" >&2
    exit 1
fi
if grep -Fq "panic: '" "$LOG_FILE"; then
    echo "FAIL: guest kernel panic detected despite QEMU status 0" >&2
    exit 1
fi

echo "PRELIMINARY_RUN_RESULT=QEMU_EXIT_0" | tee -a "$LOG_FILE"
