#!/usr/bin/env bash
# C15: run the pinned QEMU 9.2.1 (LA) inside the contest container, so
# host-side qemu libjpeg issues cannot break the ext4-lock gate.
# The -kernel and -drive file=... args are translated to container mounts;
# every other arg is passed through.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKDIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
QEMU_ROOT="${QEMU_ROOT:-$WORKDIR/2026OSImage-Pub/.local/qemu-9.2.1}"
CONTEST_IMAGE="${CONTEST_IMAGE:-zhouzhouyi/os-contest:20260510}"

KERNEL_PATH=""
IMAGE_PATH=""
ARGS=()
i=0
while [ "$i" -lt "$#" ]; do
    a="${*:i+1:1}"
    case "$a" in
        -kernel)
            KERNEL_PATH="${*:i+2:1}"
            i=$((i + 2))
            ;;
        -drive)
            # next arg is file=<path>,if=none,...
            nxt="${*:i+2:1}"
            case "$nxt" in
                file=*)
                    f="${nxt#file=}"
                    IMAGE_PATH="${f%%,*}"
                    i=$((i + 2))
                    ;;
                *)
                    ARGS+=("$a" "$nxt")
                    i=$((i + 2))
                    ;;
            esac
            ;;
        *)
            ARGS+=("$a")
            i=$((i + 1))
            ;;
    esac
done

MOUNTS=()
[ -n "$KERNEL_PATH" ] && MOUNTS+=(-v "$KERNEL_PATH:/input/kernel:ro")
[ -n "$IMAGE_PATH" ] && MOUNTS+=(-v "$IMAGE_PATH:/input/sdcard.img:ro")

QEMU_NAME="${QEMU_NAME:-qemu-system-loongarch64}"
exec docker run --rm --network none --user "$(id -u):$(id -g)" \
    "${MOUNTS[@]}" \
    -v "$QEMU_ROOT:/opt/qemu921:ro" \
    "$CONTEST_IMAGE" \
    "/opt/qemu921/bin/$QEMU_NAME" \
    -L /opt/qemu921/share/qemu \
    -kernel /input/kernel \
    -drive file=/input/sdcard.img,if=none,format=raw,id=x0 \
    "${ARGS[@]}"
