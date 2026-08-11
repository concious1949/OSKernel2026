#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
ARCH="${1:-}"
TEST_IMAGE="${TEST_IMAGE:?set TEST_IMAGE to the disposable repro image}"
CONTEST_IMAGE="${CONTEST_IMAGE:-zhouzhouyi/os-contest:20260510}"
EXPECTED_IMAGE_ID="sha256:60e9bfa0ecdc6be93d9beb6b1d249f34163b08e32e97f090590a93a92e9357ac"
QEMU_ROOT="${QEMU_921_ROOT:-/home/yxzhang/qemu-9.2.1-final-2026}"
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-60}"
OUTPUT_FILE="${LOG_FILE:-$(mktemp)}"
REMOVE_OUTPUT=false

if [[ -z "${LOG_FILE:-}" ]]; then
    REMOVE_OUTPUT=true
fi

cleanup() {
    if [[ "$REMOVE_OUTPUT" == true ]]; then
        rm -f "$OUTPUT_FILE"
    fi
}
trap cleanup EXIT

case "$ARCH" in
    rv)
        KERNEL="${KERNEL:-${ROOT_DIR}/kernel-rv}"
        QEMU_NAME=qemu-system-riscv64
        ;;
    la)
        KERNEL="${KERNEL:-${ROOT_DIR}/kernel-la}"
        QEMU_NAME=qemu-system-loongarch64
        ;;
    *)
        echo "usage: $0 rv|la" >&2
        exit 2
        ;;
esac

[[ -f "$KERNEL" ]] || {
    echo "FAIL: kernel missing: $KERNEL" >&2
    exit 1
}
[[ -f "$TEST_IMAGE" ]] || {
    echo "FAIL: repro image missing: $TEST_IMAGE" >&2
    exit 1
}
[[ -x "$QEMU_ROOT/bin/$QEMU_NAME" ]] || {
    echo "FAIL: QEMU missing: $QEMU_ROOT/bin/$QEMU_NAME" >&2
    exit 1
}

actual_image_id="$(docker image inspect --format '{{.Id}}' "$CONTEST_IMAGE")"
[[ "$actual_image_id" == "$EXPECTED_IMAGE_ID" ]] || {
    echo "FAIL: contest image ID is $actual_image_id" >&2
    exit 1
}

container_script="$(cat <<'EOF'
set -euo pipefail

qemu="/opt/qemu921/bin/$FINAL_QEMU_NAME"
"$qemu" --version | sed -n '1p'

if [[ "$FINAL_ARCH" == rv ]]; then
    qemu_args=(
        -L /opt/qemu921/share/qemu
        -machine virt
        -kernel /input/kernel
        -m 1G
        -nographic
        -smp 1
        -bios default
        -snapshot
        -drive file=/input/sdcard.img,if=none,format=raw,id=x0
        -device virtio-blk-device,drive=x0,bus=virtio-mmio-bus.0
        -no-reboot
        -device virtio-net-device,netdev=net
        -netdev user,id=net
        -rtc base=utc
    )
else
    qemu_args=(
        -L /opt/qemu921/share/qemu
        -kernel /input/kernel
        -m 1G
        -nographic
        -smp 1
        -snapshot
        -drive file=/input/sdcard.img,if=none,format=raw,id=x0
        -device virtio-blk-pci,drive=x0
        -no-reboot
        -device virtio-net-pci,netdev=net0
        -netdev user,id=net0
        -rtc base=utc
    )
fi

timeout "$FINAL_TIMEOUT_SECONDS" "$qemu" "${qemu_args[@]}"
EOF
)"

set +e
docker run --rm \
    --network none \
    --user "$(id -u):$(id -g)" \
    -e "FINAL_ARCH=$ARCH" \
    -e "FINAL_QEMU_NAME=$QEMU_NAME" \
    -e "FINAL_TIMEOUT_SECONDS=$TIMEOUT_SECONDS" \
    -v "$KERNEL:/input/kernel:ro" \
    -v "$TEST_IMAGE:/input/sdcard.img:ro" \
    -v "$QEMU_ROOT:/opt/qemu921:ro" \
    "$CONTEST_IMAGE" \
    bash -c "$container_script" 2>&1 | tee "$OUTPUT_FILE"
qemu_status=${PIPESTATUS[0]}
set -e

[[ "$qemu_status" -eq 0 ]] || {
    echo "FAIL: QEMU exited with status $qemu_status" >&2
    exit 1
}

normalized="$(mktemp)"
trap 'rm -f "$normalized"; cleanup' EXIT
tr -d '\r' < "$OUTPUT_FILE" > "$normalized"

if grep -Fq "panic: '" "$normalized"; then
    echo "FAIL: guest kernel panic detected" >&2
    exit 1
fi
grep -Fq '#### OS COMP TEST GROUP START loader-repro-glibc ####' "$normalized" || {
    echo "FAIL: loader repro did not start" >&2
    exit 1
}
grep -Fq '#### OS COMP TEST GROUP END loader-repro-glibc ####' "$normalized" || {
    echo "FAIL: loader repro did not end" >&2
    exit 1
}
grep -Fq 'LOADER_REPRO status=OK ' "$normalized" || {
    echo "FAIL: dynamic glibc command did not execute" >&2
    exit 1
}

echo "PASS: $ARCH dynamic glibc command executed"
