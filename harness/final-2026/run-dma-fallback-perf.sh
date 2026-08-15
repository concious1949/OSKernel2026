#!/usr/bin/env bash
#
# C14-pivot dma-fallback perf guard runner (RISC-V64 / LoongArch64).
# Cross-compiles the dma-fallback (C239 fragment-storm) test in the pinned
# contest container, prepares a disposable modified copy of the official
# image (e2fsck -fy, debugfs injection of the official dma-fallback
# testcode + test binary), boots it under the pinned QEMU 9.2.1 contest
# shape (8 GiB, 8 vCPUs, -snapshot), and records serial.log + status +
# hashes into a new ARTIFACT_DIR with an early-stop watcher on the group's
# exit marker. The host side does not judge; it records evidence.
#
# Usage:
#   KERNEL=/path/to/kernel-rv|kernel-la TEST_IMAGE=/path/to/NEW.img \
#     ARTIFACT_DIR=/path/to/new-dir ./run-dma-fallback-perf.sh rv|la
#
# Defaults target the canonical sirgroup layout (2026OSImage-Pub/.local).

set -euo pipefail

ARCH="${1:?set ARCH to rv or la}"
KERNEL="${KERNEL:?set KERNEL to the diagnostic kernel}"
TEST_IMAGE="${TEST_IMAGE:?set TEST_IMAGE to a NEW disposable image path}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKDIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
QEMU_ROOT="${QEMU_ROOT:-$WORKDIR/2026OSImage-Pub/.local/qemu-9.2.1}"
CONTEST_IMAGE="${CONTEST_IMAGE:-zhouzhouyi/os-contest:20260510}"
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-300}"
ARTIFACT_DIR="${ARTIFACT_DIR:?set ARTIFACT_DIR to a new evidence directory}"
OFFICIAL_ASSET_ROOT="${OFFICIAL_ASSET_ROOT:-$WORKDIR/2026OSImage-Pub/.local/official-assets/b5ec6ef8}"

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

echo "=== dma-fallback perf guard ($ARCH) ==="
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

# ---- Step 2: prepare the disposable image (incl. /.loader_trace marker) ----
cp "$OFFICIAL_IMAGE" "$TEST_IMAGE"
: > "$ARTIFACT_DIR/loader_trace_marker"
docker run --rm --network=none \
    -v "$WORKDIR:/workspace:ro" \
    -v "$ARTIFACT_DIR:/artifacts:ro" \
    -v "$TEST_IMAGE:/img.img:rw" \
    "$CONTEST_IMAGE" \
    bash -c "
        e2fsck -fy /img.img >/dev/null 2>&1 || true
        debugfs -w -f /workspace/$INSTALL_DEBUGFS /img.img
    "
# OJ-aligned /.loader_trace marker (diag-only, disposable copy): the mmap
# repro shape injects it; the dma perf guard matches that shape so the
# exec-path timing (and any [first-fault] diagnostics) align across the
# A/B.  Official image untouched.
docker run --rm --network=none     -v "$TEST_IMAGE:/img.img:rw"     "$CONTEST_IMAGE" bash -c '
        touch /tmp/mk
        printf "write /tmp/mk /.loader_trace\n" | debugfs -w -f - /img.img > /dev/null 2>&1
    '
echo "image prepared: $TEST_IMAGE"

# ---- Step 3: boot ----
{
    printf '%s\n' 'run_kind=dma-fallback-perf-guard'
    printf 'arch=%s\n' "$ARCH"
    printf 'kernel=%s\n' "$KERNEL"
    printf 'test_image=%s\n' "$TEST_IMAGE"
    printf 'qemu_root=%s\n' "$QEMU_ROOT"
    printf 'contest_image=%s\n' "$CONTEST_IMAGE"
    printf 'timeout_seconds=%s\n' "$TIMEOUT_SECONDS"
    printf '%s\n' 'image_write_policy=read-only-mount-plus-qemu-snapshot'
    printf '%s\n' 'loader_trace_marker=injected'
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
"$qemu" \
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
    > /evidence/serial.log 2>&1 &
qemu_pid=$!
# Early-stop watcher: the repro group finishes right after the test binary
# exits; the official image then burns minutes on trailing groups. Stop
# QEMU the moment the exit marker appears (evidence complete), or at the
# TRACE_TIMEOUT_SECONDS cap.
stop_reason="timeout"
for i in $(seq 1 "$TRACE_TIMEOUT_SECONDS"); do
    if ! kill -0 "$qemu_pid" 2>/dev/null; then
        stop_reason="qemu-exited"
        break
    fi
    if grep -qa "dma-fallback exit=" /evidence/serial.log; then
        stop_reason="early-stop-repro-done"
        sleep 2
        kill "$qemu_pid" 2>/dev/null
        break
    fi
    sleep 1
done
if kill -0 "$qemu_pid" 2>/dev/null; then
    stop_reason="timeout-cap"
    kill "$qemu_pid" 2>/dev/null
fi
wait "$qemu_pid"
qemu_status=$?
printf "%s\n" "$stop_reason" > /evidence/termination-reason.txt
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
echo "--- marker summary (host echo, not a judge) ---"
grep -a -E "DMAFB|dma-fallback exit|GROUP (START|END)" \
    "$ARTIFACT_DIR/serial.log" | tail -40 || true
