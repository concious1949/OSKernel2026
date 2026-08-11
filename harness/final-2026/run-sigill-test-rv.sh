#!/usr/bin/env bash
#
# C240 focused SIGILL contract runner (RISC-V). Runs the given diagnostic
# kernel-rv against a disposable modified copy of the official RV image under
# the pinned QEMU 9.2.1 contest shape (8 GiB, 8 vCPUs, -snapshot,
# virtio-blk on mmio bus), and saves serial.log + status + hashes into a new
# ARTIFACT_DIR. The host side does not judge; it records evidence.
#
# Usage:
#   KERNEL=/path/to/kernel-rv TEST_IMAGE=/path/to/modified.img \
#     ARTIFACT_DIR=/path/to/new-dir [TIMEOUT_SECONDS=300] \
#     ./run-sigill-test-rv.sh
#
# Prerequisites: the pinned contest container zhouzhouyi/os-contest:20260510
# and QEMU 9.2.1 under 2026OSImage-Pub/.local/qemu-9.2.1.

set -euo pipefail

KERNEL="${KERNEL:?set KERNEL to the diagnostic kernel-rv}"
TEST_IMAGE="${TEST_IMAGE:?set TEST_IMAGE to the modified disposable RV image}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
LOCAL="$ROOT/2026OSImage-Pub/.local"
QEMU_ROOT="${QEMU_ROOT:-$LOCAL/qemu-9.2.1}"
CONTEST_IMAGE="${CONTEST_IMAGE:-zhouzhouyi/os-contest:20260510}"
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-300}"
ARTIFACT_DIR="${ARTIFACT_DIR:?set ARTIFACT_DIR to a new evidence directory}"

case "$TIMEOUT_SECONDS" in
    ''|0|*[!0-9]*)
        printf '%s\n' "TIMEOUT_SECONDS must be a positive integer" >&2
        exit 2
        ;;
esac

test -f "$KERNEL"
test -f "$TEST_IMAGE"
test -x "$QEMU_ROOT/bin/qemu-system-riscv64"
test -d "$QEMU_ROOT/share/qemu"
test ! -e "$ARTIFACT_DIR"
mkdir -p "$ARTIFACT_DIR"

{
    printf '%s\n' 'run_kind=c240-sigill-focused'
    printf 'arch=%s\n' 'rv'
    printf 'kernel=%s\n' "$KERNEL"
    printf 'test_image=%s\n' "$TEST_IMAGE"
    printf 'qemu_root=%s\n' "$QEMU_ROOT"
    printf 'contest_image=%s\n' "$CONTEST_IMAGE"
    printf 'timeout_seconds=%s\n' "$TIMEOUT_SECONDS"
    printf '%s\n' 'image_write_policy=read-only-mount-plus-qemu-snapshot'
} > "$ARTIFACT_DIR/probe-metadata.txt"
sha256sum "$KERNEL" > "$ARTIFACT_DIR/kernel.sha256"
sha256sum "$TEST_IMAGE" > "$ARTIFACT_DIR/image.sha256"

set +e
sg docker -c "docker run --rm --network none --user \$(id -u):\$(id -g) \
    -e TRACE_TIMEOUT_SECONDS=$TIMEOUT_SECONDS \
    -v $KERNEL:/input/kernel:ro \
    -v $TEST_IMAGE:/input/sdcard.img:ro \
    -v $QEMU_ROOT:/opt/qemu921:ro \
    -v $ARTIFACT_DIR:/evidence \
    $CONTEST_IMAGE bash -c '
set -euo pipefail
qemu=/opt/qemu921/bin/qemu-system-riscv64
qemu_version=\$(\"\$qemu\" --version | sed -n \"1p\")
printf \"%s\\n\" \"\$qemu_version\" > /evidence/qemu-version.txt
case \"\$qemu_version\" in
    *\"9.2.1\"*) ;;
    *)
        printf \"%s\\n\" \"unexpected QEMU version: \$qemu_version\" >&2
        exit 2
        ;;
esac
set +e
timeout \"\$TRACE_TIMEOUT_SECONDS\" \$qemu \
    -machine virt \
    -bios default \
    -L /opt/qemu921/share/qemu \
    -kernel /input/kernel \
    -m 8G \
    -nographic \
    -smp 8 \
    -snapshot \
    -drive file=/input/sdcard.img,if=none,format=raw,id=x0 \
    -device virtio-blk-device,drive=x0,bus=virtio-mmio-bus.0 \
    -device virtio-net-device,netdev=net \
    -netdev user,id=net \
    -no-reboot \
    -rtc base=utc \
    2>&1 | tee /evidence/serial.log
qemu_status=\${PIPESTATUS[0]}
set -e
printf \"%s\\n\" \"\$qemu_status\" > /evidence/qemu-status.txt
sha256sum /evidence/serial.log > /evidence/serial.log.sha256
exit 0
'" > "$ARTIFACT_DIR/runner.log" 2>&1
docker_status=$?
set -e

printf '%s\n' "$docker_status" > "$ARTIFACT_DIR/docker-status.txt"
test -f "$ARTIFACT_DIR/serial.log"

echo "Evidence recorded in $ARTIFACT_DIR (qemu-status $(cat "$ARTIFACT_DIR/qemu-status.txt"))"
