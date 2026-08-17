#!/usr/bin/env bash
#
# C9 forced-fallback virtio-blk contract runner (RISC-V64 / LoongArch64).
# Cross-compiles the fallback test in the pinned contest container, prepares
# a disposable modified copy of the official image (e2fsck -fy, then debugfs
# injection of the testcode + test binary), boots it under the pinned QEMU
# 9.2.1 contest shape (8 GiB, 8 vCPUs, -snapshot), and records serial.log +
# status + hashes into a new ARTIFACT_DIR. The host side does not judge; it
# records evidence.
#
# Usage:
#   KERNEL=/path/to/kernel-rv|kernel-la TEST_IMAGE=/path/to/NEW.img \
#     ARTIFACT_DIR=/path/to/new-dir ./run-fallback-test.sh rv|la
#
# Prerequisites (CSLab): QEMU root /home/yxzhang/qemu-9.2.1-final-2026 and
# the pinned contest container zhouzhouyi/os-contest:20260510.

set -euo pipefail

ARCH="${1:?set ARCH to rv or la}"
KERNEL="${KERNEL:?set KERNEL to the diagnostic kernel}"
TEST_IMAGE="${TEST_IMAGE:?set TEST_IMAGE to a NEW disposable image path}"
QEMU_ROOT="${QEMU_ROOT:-/home/yxzhang/qemu-9.2.1-final-2026}"
CONTEST_IMAGE="${CONTEST_IMAGE:-zhouzhouyi/os-contest:20260510}"
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-300}"
ARTIFACT_DIR="${ARTIFACT_DIR:?set ARTIFACT_DIR to a new evidence directory}"
OFFICIAL_ASSET_ROOT="${OFFICIAL_ASSET_ROOT:-/home/yxzhang/oskernel-final-2026-official-assets/b5ec6ef8}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKDIR="$(cd "$SCRIPT_DIR/../.." && pwd)"

case "$ARCH" in
    rv)
        QEMU_NAME="qemu-system-riscv64"
        OFFICIAL_IMAGE="$OFFICIAL_ASSET_ROOT/work/images/sdcard-rv-pub.img"
        BIN_NAME="dma-fallback-rv"
        COMPILER="riscv64-linux-gnu-gcc"
        INSTALL_DEBUGFS="harness/final-2026/install-dma-fallback-rv.debugfs"
        QEMU_DRIVE_ARGS="-machine virt -drive file=/input/sdcard.img,if=none,format=raw,id=x0 -device virtio-blk-device,drive=x0,bus=virtio-mmio-bus.0"
        QEMU_NET_ARGS="-device virtio-net-device,netdev=net -netdev user,id=net"
        ;;
    la)
        QEMU_NAME="qemu-system-loongarch64"
        OFFICIAL_IMAGE="$OFFICIAL_ASSET_ROOT/work/images/sdcard-la-pub.img"
        BIN_NAME="dma-fallback-la"
        COMPILER="loongarch64-linux-gnu-gcc"
        INSTALL_DEBUGFS="harness/final-2026/install-dma-fallback-la.debugfs"
        QEMU_DRIVE_ARGS="-drive file=/input/sdcard.img,if=none,format=raw,id=x0 -device virtio-blk-pci,drive=x0"
        QEMU_NET_ARGS="-device virtio-net-pci,netdev=net0 -netdev user,id=net0"
        ;;
    *)
        echo "unknown arch: $ARCH" >&2
        exit 2
        ;;
esac

test -f "$KERNEL"
test -f "$OFFICIAL_IMAGE"
test -x "$QEMU_ROOT/bin/$QEMU_NAME"
test -d "$QEMU_ROOT/share/qemu"
test ! -e "$ARTIFACT_DIR"
mkdir -p "$ARTIFACT_DIR"

echo "=== C9 fallback test ($ARCH) ==="
echo "kernel:       $KERNEL"
echo "official img: $OFFICIAL_IMAGE"
echo "test image:   $TEST_IMAGE"
echo "artifact dir: $ARTIFACT_DIR"

# ---- Step 1: cross-compile the test binary ----
docker run --rm --network=none \
    -v "$WORKDIR:/workspace:ro" \
    -v "$ARTIFACT_DIR:/artifacts" \
    "$CONTEST_IMAGE" \
    bash -c "$COMPILER -static -O2 -Wall -Wextra -Werror -o /artifacts/$BIN_NAME /workspace/harness/final-2026/dma-fallback-test.c"
echo "cross-compiled $BIN_NAME"

# ---- Step 2: prepare the disposable image ----
cp "$OFFICIAL_IMAGE" "$TEST_IMAGE"
docker run --rm --network=none \
    -v "$WORKDIR:/workspace:ro" \
    -v "$ARTIFACT_DIR:/artifacts:ro" \
    -v "$TEST_IMAGE:/img.img:rw" \
    "$CONTEST_IMAGE" \
    bash -c "
        e2fsck -fy /img.img >/dev/null 2>&1 || true
        debugfs -w -f /workspace/$INSTALL_DEBUGFS /img.img
    "
echo "image prepared: $TEST_IMAGE"

# ---- Step 3: boot ----
{
    printf '%s\n' 'run_kind=c9-dma-fallback-forced'
    printf 'arch=%s\n' "$ARCH"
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
    -e "QEMU_DRIVE_ARGS=$QEMU_DRIVE_ARGS" \
    -e "QEMU_NET_ARGS=$QEMU_NET_ARGS" \
    -v "$KERNEL:/input/kernel:ro" \
    -v "$TEST_IMAGE:/input/sdcard.img:ro" \
    -v "$QEMU_ROOT:/opt/qemu921:ro" \
    -v "$ARTIFACT_DIR:/evidence" \
    "$CONTEST_IMAGE" bash -c '
set -euo pipefail
qemu=/opt/qemu921/bin/'"$QEMU_NAME"'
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
    $QEMU_DRIVE_ARGS \
    -no-reboot \
    $QEMU_NET_ARGS \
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
