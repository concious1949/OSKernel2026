#!/usr/bin/env bash

set -euo pipefail

QEMU_921_ROOT="${QEMU_921_ROOT:-/opt/qemu921}"
exec "$QEMU_921_ROOT/bin/qemu-system-loongarch64" \
    -L "$QEMU_921_ROOT/share/qemu" "$@"
