#!/usr/bin/env bash
#
# C7 focused SA_SIGINFO contract runner (LoongArch64). Runs the given
# diagnostic kernel-la against a disposable modified copy of the official LA
# image under the pinned QEMU 9.2.1 contest shape (8 GiB, 8 vCPUs, -snapshot,
# virtio-blk), and saves serial.log + status + hashes into a new
# ARTIFACT_DIR. The host side does not judge; it records evidence.
#
# Usage:
#   KERNEL=/path/to/kernel-la TEST_IMAGE=/path/to/modified.img \
#     ARTIFACT_DIR=/path/to/new-dir [TIMEOUT_SECONDS=240] \
#     ./run-siginfo-test-la.sh
#
# Image build (proven sequence): the official image ships with a pending
# journal (needs_recovery) that the guest replays at mount, reverting
# debugfs writes — so FIRST clear the journal on the pristine copy with
# e2fsck -fy, THEN apply install-<name>.debugfs (rm + write +
# set_inode_field, container e2fsprogs), then boot. No e2fsck after
# injection.
#   e2fsck -fy /tmp/siginfo-la.img
#   docker run --rm --network none \
#     -v "$PWD:/workspace:ro" -v /path/to/binaries:/artifacts:ro \
#     -v /tmp/siginfo-la.img:/img.img:rw \
#     zhouzhouyi/os-contest:20260510 \
#     sh -c 'debugfs -w -f /workspace/harness/final-2026/install-siginfo-test.debugfs /img.img'
#
# Prerequisites (CSLab): QEMU root /home/yxzhang/qemu-9.2.1-final-2026 and
# the pinned contest container zhouzhouyi/os-contest:20260510.

set -euo pipefail

KERNEL="${KERNEL:?set KERNEL to the diagnostic kernel-la}"
TEST_IMAGE="${TEST_IMAGE:?set TEST_IMAGE to the modified disposable LA image}"
QEMU_ROOT="${QEMU_ROOT:-/home/yxzhang/qemu-9.2.1-final-2026}"
CONTEST_IMAGE="${CONTEST_IMAGE:-zhouzhouyi/os-contest:20260510}"
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-240}"
ARTIFACT_DIR="${ARTIFACT_DIR:?set ARTIFACT_DIR to a new evidence directory}"

case "$TIMEOUT_SECONDS" in
    ''|0|*[!0-9]*)
        printf '%s\n' "TIMEOUT_SECONDS must be a positive integer" >&2
        exit 2
        ;;
esac

test -f "$KERNEL"
test -f "$TEST_IMAGE"
test -x "$QEMU_ROOT/bin/qemu-system-loongarch64"
test -d "$QEMU_ROOT/share/qemu"
test ! -e "$ARTIFACT_DIR"
mkdir -p "$ARTIFACT_DIR"

{
    printf '%s\n' 'run_kind=c7-siginfo-focused'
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
docker run --rm --network none --user "$(id -u):$(id -g)" \
    -e "TRACE_TIMEOUT_SECONDS=$TIMEOUT_SECONDS" \
    -v "$KERNEL:/input/kernel:ro" \
    -v "$TEST_IMAGE:/input/sdcard.img:ro" \
    -v "$QEMU_ROOT:/opt/qemu921:ro" \
    -v "$ARTIFACT_DIR:/evidence" \
    "$CONTEST_IMAGE" bash -c '
set -euo pipefail
qemu=/opt/qemu921/bin/qemu-system-loongarch64
qemu_version=$("$qemu" --version | sed -n "1p")
printf "%s\n" "$qemu_version" > /evidence/qemu-version.txt
case "$qemu_version" in
    *"9.2.1"*) ;;
    *)
        printf "%s\n" "unexpected QEMU version: $qemu_version" >&2
        exit 2
        ;;
esac
set +e
timeout "$TRACE_TIMEOUT_SECONDS" "$qemu" \
    -L /opt/qemu921/share/qemu \
    -kernel /input/kernel \
    -m 8G \
    -nographic \
    -smp 8 \
    -snapshot \
    -drive file=/input/sdcard.img,if=none,format=raw,id=x0 \
    -device virtio-blk-pci,drive=x0 \
    -no-reboot \
    -device virtio-net-pci,netdev=net0 \
    -netdev user,id=net0 \
    -rtc base=utc \
    2>&1 | tee /evidence/serial.log
qemu_status=${PIPESTATUS[0]}
set -e
printf "%s\n" "$qemu_status" > /evidence/qemu-status.txt
sha256sum /evidence/serial.log > /evidence/serial.log.sha256
exit 0
'
docker_status=$?
set -e

printf '%s\n' "$docker_status" > "$ARTIFACT_DIR/docker-status.txt"
test -f "$ARTIFACT_DIR/serial.log"

echo "Evidence recorded in $ARTIFACT_DIR (qemu-status $(cat "$ARTIFACT_DIR/qemu-status.txt"))"
