#!/usr/bin/env bash
#
# C15 step-2 deadlock-holder capture: LA focused timed-build freeze under
# the pinned QEMU 9.2.1 shape (8 GiB, 8 vCPUs, -snapshot) + gdbstub on
# container loopback ONLY (container --network none; QEMU -gdb
# tcp:127.0.0.1:1234; gdb-multiarch connects from the SAME container).
#
# Reproduces the deterministic ~90 s freeze, then pauses all harts and
# records threads / pc/ra/sp / backtraces / stack windows / spin-site
# disassembly / the EXT4_GLOBAL lock byte — the same-hart evidence for
# "outer ext4 writeat holds EXT4_GLOBAL -> user_cow_int -> nested readat".
#
# Usage:
#   KERNEL=/path/to/kernel-la TEST_IMAGE=/path/to/NEW.img \
#     ARTIFACT_DIR=/path/to/new-dir \
#     ./run-deadlock-capture.sh
#
# Exit 0 = capture recorded; 1 = failed before capture; 3 = usage.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKDIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
KERNEL="${KERNEL:?set KERNEL to the LA stallprobe kernel (freeze-repro kernel)}"
TEST_IMAGE="${TEST_IMAGE:?set TEST_IMAGE to the la-timed-build test image}"
ARTIFACT_DIR="${ARTIFACT_DIR:?set ARTIFACT_DIR to a new evidence directory}"
QEMU_ROOT="${QEMU_ROOT:-$WORKDIR/2026OSImage-Pub/.local/qemu-9.2.1}"
CONTEST_IMAGE="${CONTEST_IMAGE:-zhouzhouyi/os-contest:20260510}"
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-420}"

# docker -v mounts require absolute host paths
KERNEL="$(readlink -f "$KERNEL")"
TEST_IMAGE="$(readlink -f "$TEST_IMAGE")"
ARTIFACT_DIR="$(readlink -f "$ARTIFACT_DIR")"
QEMU_ROOT="$(readlink -f "$QEMU_ROOT")"

test -f "$KERNEL"
test -f "$TEST_IMAGE"
test ! -e "$ARTIFACT_DIR"
mkdir -p "$ARTIFACT_DIR"

echo "=== deadlock-holder capture (LA focused timed-build freeze) ==="
echo "kernel:       $KERNEL"
echo "test image:   $TEST_IMAGE"
echo "artifact dir: $ARTIFACT_DIR"

printf '%s\n' 'run_kind=deadlock-capture' 'arch=la' 'test=la-timed-build+gdbstub' \
    "kernel=$KERNEL" "test_image=$TEST_IMAGE" \
    "contest_image=$CONTEST_IMAGE" "timeout_seconds=$TIMEOUT_SECONDS" \
    > "$ARTIFACT_DIR/probe-metadata.txt"
sha256sum "$KERNEL" > "$ARTIFACT_DIR/kernel.sha256"
sha256sum "$TEST_IMAGE" > "$ARTIFACT_DIR/image.sha256"

set +e
docker run --rm --network none --user "$(id -u):$(id -g)" \
    -e "WAIT_CAP=${WAIT_CAP:-480}" \
    -v "$KERNEL:/input/kernel:ro" \
    -v "$TEST_IMAGE:/input/sdcard.img:ro" \
    -v "$QEMU_ROOT:/opt/qemu921:ro" \
    -v "$SCRIPT_DIR/deadlock-capture.gdb:/capture.gdb:ro" \
    -v "$SCRIPT_DIR/monitor-query.py:/monitor-query.py:ro" \
    -v "$ARTIFACT_DIR:/evidence" \
    "$CONTEST_IMAGE" bash -c '
set -euo pipefail
qemu=/opt/qemu921/bin/qemu-system-loongarch64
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
    -drive file=/input/sdcard.img,if=none,format=raw,id=x0 \
    -device virtio-blk-pci,drive=x0 \
    -no-reboot \
    -device virtio-net-pci,netdev=net0 -netdev user,id=net0 \
    -rtc base=utc \
    -gdb tcp:127.0.0.1:1234 \
    -monitor unix:/tmp/mon.sock,server,nowait \
    > /evidence/serial.log 2>&1 &
qemu_pid=$!
stop_reason="no-first-compile"
# The freeze fires during the FIRST compiles (2/2 prior runs: 10
# Compiling lines then total silence).  The std prebuild before the first
# Compiling line is load-dependent (one capture interrupted at the 90 s
# watchdog with zero Compiling lines and found a NORMAL running kernel),
# so the trigger is the FIRST Compiling line, not the watchdog.
for i in $(seq 1 "${WAIT_CAP:-480}"); do
    if ! kill -0 "$qemu_pid" 2>/dev/null; then stop_reason="qemu-exited"; break; fi
    if grep -qa "Compiling" /evidence/serial.log; then
        stop_reason="first-compile-seen"
        break
    fi
    sleep 1
done
# 75 s margin: the freeze lands ~30-60 s after the first Compiling line
# (focused-shape history), plus host-load slack.
sleep 75
# Pause all harts and dump everything through the gdbstub (pass A).
gdb-multiarch -q -batch -x /capture.gdb > /evidence/gdb-capture-a.txt 2>&1
gdb_status=$?
# Freeze check: any thread PC at the EXT4_GLOBAL spin (…009ec10) or the
# executor exit_code spin (…00319a0) site — the x/bx and x/i dump lines
# always print those addresses, so match the THREAD pc lines only.
if grep -aqE "pc +0x90000000800(9ec10|319a0)" /evidence/gdb-capture-a.txt; then
    stop_reason="$stop_reason+freeze-confirmed"
else
    # Normal running kernel — the freeze may set in later: resume, wait,
    # and dump again.
    sleep 45
    gdb-multiarch -q -batch -x /capture.gdb > /evidence/gdb-capture-b.txt 2>&1
    gdb_status=$?
    stop_reason="$stop_reason+pass-b"
fi
# Device-side virtio state: the guest stays frozen after the gdb detach
# (nothing can progress), so the monitor snapshot shows the same ring
# state.  info virtio lists every queue avail/used index as the DEVICE
# sees it — decisive for "request never reached the device" vs
# "completed but the guest missed it".
if [ -S /tmp/mon.sock ]; then
    python3 /monitor-query.py > /evidence/monitor-virtio.txt 2>&1 || true
fi
printf "gdb_status=%d\n" "$gdb_status" > /evidence/gdb-status.txt
kill "$qemu_pid" 2>/dev/null
wait "$qemu_pid"
qemu_status=$?
printf "%s\n" "$stop_reason" > /evidence/termination-reason.txt
printf "%s\n" "$qemu_status" > /evidence/qemu-status.txt
sha256sum /evidence/serial.log > /evidence/serial.log.sha256
exit 0
'
docker_status=$?
set -e

printf '%s\n' "$docker_status" > "$ARTIFACT_DIR/docker-status.txt"
test -f "$ARTIFACT_DIR/serial.log"
test -f "$ARTIFACT_DIR/gdb-capture-a.txt"

echo "Evidence recorded in $ARTIFACT_DIR (qemu-status $(cat "$ARTIFACT_DIR/qemu-status.txt"), stop $(cat "$ARTIFACT_DIR/termination-reason.txt"), gdb $(cat "$ARTIFACT_DIR/gdb-status.txt"))"
grep -a -E "=====|#[0-9]+ |pc +0x9000" "$ARTIFACT_DIR/gdb-capture-a.txt" | tail -60 || true
