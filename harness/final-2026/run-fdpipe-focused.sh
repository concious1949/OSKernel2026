#!/usr/bin/env bash
#
# C15 branch-4 focused FD/pipe lifecycle runner (exec-pipe-eof /
# jobserver-token / pipe-red) for RISC-V64 / LoongArch64.
#
# Cross-compiles the repro in the pinned contest container, prepares a
# disposable modified copy of the official image (e2fsck -fy, debugfs
# injection of the testcode + test binary), boots it under the pinned
# QEMU 9.2.1 focused shape (8 GiB, 8 vCPUs, -snapshot), early-stops on
# the group END marker, and records evidence. Host side records; it does
# not judge (marker summary only).
#
# Usage:
#   KERNEL=/path/to/kernel-rv|kernel-la TEST_IMAGE=/path/to/NEW.img \
#     ARTIFACT_DIR=/path/to/new-dir \
#     ./run-fdpipe-focused.sh rv|la exec-pipe-eof|jobserver-token|pipe-red
#
# Exit 0 = markers present (host echo, not a judge); 1 = run failed before
# markers; 3 = usage.

set -euo pipefail

ARCH="${1:-}"; TEST="${2:-}"
case "$ARCH:$TEST" in
    rv:exec-pipe-eof|la:exec-pipe-eof|rv:jobserver-token|la:jobserver-token|rv:pipe-red|la:pipe-red|la:la-timed-build|rv:rv-timed-build|rv:write-bounce|la:write-bounce|rv:fd-root-open|la:fd-root-open) ;;
    *) echo "usage: run-fdpipe-focused.sh rv|la exec-pipe-eof|jobserver-token|pipe-red|la-timed-build|rv-timed-build|write-bounce|fd-root-open" >&2; exit 3 ;;
esac

KERNEL="${KERNEL:?set KERNEL to the e572f6c feature-off kernel}"
TEST_IMAGE="${TEST_IMAGE:?set TEST_IMAGE to a NEW disposable image path}"
ARTIFACT_DIR="${ARTIFACT_DIR:?set ARTIFACT_DIR to a new evidence directory}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKDIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
QEMU_ROOT="${QEMU_ROOT:-$WORKDIR/2026OSImage-Pub/.local/qemu-9.2.1}"
CONTEST_IMAGE="${CONTEST_IMAGE:-zhouzhouyi/os-contest:20260510}"
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-300}"
OFFICIAL_ASSET_ROOT="${OFFICIAL_ASSET_ROOT:-$WORKDIR/2026OSImage-Pub/.local/official-assets/b5ec6ef8}"

case "$ARCH" in
    rv)
        QEMU_NAME="qemu-system-riscv64"
        OFFICIAL_IMAGE="$OFFICIAL_ASSET_ROOT/work/images/sdcard-rv-pub.img"
        COMPILER="riscv64-linux-gnu-gcc"
        INSTALL_DEBUGFS="install-$TEST-rv.debugfs"
        QEMU_DRIVE_ARGS="-machine virt -drive file=/input/sdcard.img,if=none,format=raw,id=x0 -device virtio-blk-device,drive=x0,bus=virtio-mmio-bus.0"
        QEMU_NET_ARGS="-device virtio-net-device,netdev=net -netdev user,id=net"
        ;;
    la)
        QEMU_NAME="qemu-system-loongarch64"
        OFFICIAL_IMAGE="$OFFICIAL_ASSET_ROOT/work/images/sdcard-la-pub.img"
        COMPILER="loongarch64-linux-gnu-gcc"
        INSTALL_DEBUGFS="install-$TEST-la.debugfs"
        QEMU_DRIVE_ARGS="-drive file=/input/sdcard.img,if=none,format=raw,id=x0 -device virtio-blk-pci,drive=x0"
        QEMU_NET_ARGS="-device virtio-net-pci,netdev=net0 -netdev user,id=net0"
        ;;
esac

test -f "$KERNEL"
test -f "$OFFICIAL_IMAGE"
test -f "$SCRIPT_DIR/$INSTALL_DEBUGFS"
if [ "$TEST" != "la-timed-build" ] && [ "$TEST" != "rv-timed-build" ]; then
    test -f "$SCRIPT_DIR/$TEST-repro.c" || test -f "$SCRIPT_DIR/$TEST-test.c"
fi
test ! -e "$ARTIFACT_DIR"
mkdir -p "$ARTIFACT_DIR"

echo "=== fd/pipe focused: $TEST ($ARCH) ==="
echo "kernel:       $KERNEL"
echo "official img: $OFFICIAL_IMAGE"
echo "test image:   $TEST_IMAGE"
echo "artifact dir: $ARTIFACT_DIR"

# ---- Step 1: cross-compile the repro (testcode-only tests skip) ----
if [ "$TEST" = "la-timed-build" ] || [ "$TEST" = "rv-timed-build" ]; then
    echo "no binary to compile for $TEST"
else
    SRC="$SCRIPT_DIR/$TEST-repro.c"
    [ -f "$SRC" ] || SRC="$SCRIPT_DIR/$TEST-test.c"
    docker run --rm --network=none \
        -v "$WORKDIR:/workspace:ro" \
        -v "$ARTIFACT_DIR:/artifacts" \
        "$CONTEST_IMAGE" \
        bash -c "$COMPILER -static -O2 -Wall -Wextra -o /artifacts/$TEST-$ARCH /workspace/harness/final-2026/$(basename "$SRC")"
    echo "cross-compiled $TEST-$ARCH"
fi

# ---- Step 2: prepare the disposable image ----
cp "$OFFICIAL_IMAGE" "$TEST_IMAGE"
docker run --rm --network=none \
    -v "$WORKDIR:/workspace:ro" \
    -v "$ARTIFACT_DIR:/artifacts:ro" \
    -v "$TEST_IMAGE:/img.img:rw" \
    "$CONTEST_IMAGE" \
    bash -c "
        e2fsck -fy /img.img >/dev/null 2>&1 || true
        debugfs -w -f /workspace/harness/final-2026/$INSTALL_DEBUGFS /img.img
    "
echo "image prepared: $TEST_IMAGE"

# ---- Step 3: boot ----
{
    printf '%s\n' 'run_kind=fdpipe-focused'
    printf 'arch=%s\n' "$ARCH"
    printf 'test=%s\n' "$TEST"
    printf 'kernel=%s\n' "$KERNEL"
    printf 'contest_image=%s\n' "$CONTEST_IMAGE"
    printf 'timeout_seconds=%s\n' "$TIMEOUT_SECONDS"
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
    *) printf "%s\n" "unexpected QEMU version: $qemu_version" >&2; exit 2 ;;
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
stop_reason="timeout"
for i in $(seq 1 "$TRACE_TIMEOUT_SECONDS"); do
    if ! kill -0 "$qemu_pid" 2>/dev/null; then
        stop_reason="qemu-exited"
        break
    fi
    if grep -qa "OS COMP TEST GROUP END buildstorm" /evidence/serial.log; then
        stop_reason="early-stop-group-end"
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

echo "Evidence recorded in $ARTIFACT_DIR (qemu-status $(cat "$ARTIFACT_DIR/qemu-status.txt"), stop $(cat "$ARTIFACT_DIR/termination-reason.txt"))"
echo "--- marker summary (host echo, not a judge) ---"
grep -a -E "EXEPIPE|JOBTOK|pipe-red|GROUP (START|END)|\[SIGSEGV\]|panic:" \
    "$ARTIFACT_DIR/serial.log" | tail -40 || true
