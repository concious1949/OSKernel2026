#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
KERNEL="${KERNEL:-${ROOT_DIR}/kernel-rv}"
TEST_IMAGE="${TEST_IMAGE:?set TEST_IMAGE to the disposable uptime image}"
QEMU_BIN="${QEMU_BIN:-qemu-system-riscv64}"
ARTIFACT_DIR="${ARTIFACT_DIR:?set ARTIFACT_DIR for logs and backtraces}"
ITERATIONS="${ITERATIONS:-10}"
PROBE_TICKS="${PROBE_TICKS:-32}"
GDB_PORT="${GDB_PORT:-1235}"

mkdir -p "$ARTIFACT_DIR"

for run in $(seq 1 "$ITERATIONS"); do
    log="$ARTIFACT_DIR/rv-uptime-startup-probe-${run}.log"
    bt="$ARTIFACT_DIR/rv-uptime-startup-probe-${run}.bt"

    "$QEMU_BIN" \
        -machine virt \
        -kernel "$KERNEL" \
        -m 1G \
        -nographic \
        -smp 1 \
        -bios default \
        -snapshot \
        -drive "file=$TEST_IMAGE,if=none,format=raw,id=x0" \
        -device virtio-blk-device,drive=x0,bus=virtio-mmio-bus.0 \
        -no-reboot \
        -device virtio-net-device,netdev=net \
        -netdev user,id=net \
        -rtc base=utc \
        -gdb "tcp::$GDB_PORT" > "$log" 2>&1 &
    qemu_pid=$!

    for _ in $(seq 1 "$PROBE_TICKS"); do
        if ! kill -0 "$qemu_pid" 2>/dev/null; then
            break
        fi
        sleep 0.25
    done

    if kill -0 "$qemu_pid" 2>/dev/null; then
        set +e
        timeout 10 gdb-multiarch --batch \
            -ex 'set pagination off' \
            -ex "file $KERNEL" \
            -ex "target remote :$GDB_PORT" \
            -ex 'info threads' \
            -ex 'thread apply all bt' > "$bt" 2>&1
        gdb_status=$?
        kill "$qemu_pid" 2>/dev/null
        wait "$qemu_pid" 2>/dev/null
        set -e
        echo "HANG: run=$run gdb_status=$gdb_status log=$log backtrace=$bt"
        exit 2
    fi

    set +e
    wait "$qemu_pid"
    qemu_status=$?
    set -e
    if [ "$qemu_status" -ne 0 ]; then
        echo "FAIL: run=$run qemu_status=$qemu_status log=$log"
        exit 1
    fi

    grep -Eq 'UPTIME_REPRO before=[0-9]+ after=[0-9]+ delta=[1-9][0-9]*' "$log" || {
        echo "FAIL: run=$run missing uptime result log=$log"
        exit 1
    }
    echo "PASS: run=$run"
done

echo "PASS: no startup hang in $ITERATIONS runs"
