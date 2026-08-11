#!/usr/bin/env bash
# C11 storage-contract focused runner (RV or LA, DIAGNOSTIC-class focused
# test — never official). Boots a disposable image with ONLY the
# /glibc/buildstorm_testcode.sh group script replaced by the
# storage-contract testcode + binary, under the pinned container + QEMU
# 9.2.1 + 8 GiB + 8 vCPU + -snapshot, 300 s cap (the test itself is
# seconds; the cap covers boot + group dispatch).
# Usage: run-storage-contract.sh rv|la KERNEL_PATH
set -euo pipefail
ARCH="${1:-}"
KERNEL="${2:-}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
LOCAL="$ROOT/2026OSImage-Pub/.local"
ASSETS="$LOCAL/official-assets/b5ec6ef8"
BINARIES="$LOCAL/builds/focused-binaries-20260809"
CONTEST_IMAGE="${CONTEST_IMAGE:-zhouzhouyi/os-contest:20260510}"
LOG_ROOT="${LOG_ROOT:-$LOCAL/logs}"
RUN_ID="${RUN_ID:-storage-contract-$ARCH-$(date -u +%Y%m%dT%H%M%SZ)}"
ART="$LOG_ROOT/$RUN_ID"

case "$ARCH" in
  rv)
    IMG_SRC="$ASSETS/work/images/sdcard-rv-pub.img"
    QEMU_BIN="qemu-system-riscv64"
    INSTALL="install-storage-contract-rv.debugfs"
    ;;
  la)
    IMG_SRC="$ASSETS/work/images/sdcard-la-pub.img"
    QEMU_BIN="qemu-system-loongarch64"
    INSTALL="install-storage-contract-la.debugfs"
    ;;
  *) echo "usage: run-storage-contract.sh rv|la KERNEL"; exit 1 ;;
esac
IMG="$LOCAL/images/sc-$ARCH.img"
test -f "$KERNEL" || { echo "FAIL: kernel $KERNEL" >&2; exit 1; }
mkdir -p "$ART"

if [ ! -f "$IMG" ]; then
  cp --reflink=auto "$IMG_SRC" "$IMG"
  sg docker -c "docker run --rm --network none -v $IMG:/img.img:rw \
    $CONTEST_IMAGE e2fsck -fy /img.img > /dev/null 2>&1" || true
  sg docker -c "docker run --rm --network none \
    -v $ROOT/harness/final-2026:/workspace/harness/final-2026:ro \
    -v $BINARIES:/artifacts:ro \
    -v $IMG:/img.img:rw \
    $CONTEST_IMAGE \
    debugfs -w -f /workspace/harness/final-2026/$INSTALL /img.img" \
    > "$ART/install.log" 2>&1
fi

{
  echo "RUN_ID=$RUN_ID"
  echo "RUN_KIND=focused-storage-contract (not official)"
  echo "ARCH=$ARCH"
  echo "KERNEL_SHA256=$(sha256sum "$KERNEL" | cut -d' ' -f1)"
  echo "IMAGE_SHA256=$(sha256sum "$IMG" | cut -d' ' -f1)"
} > "$ART/run-metadata.txt"

set +e
sg docker -c "docker run --rm --network none --user \$(id -u):\$(id -g) \
  -e TRACE_TIMEOUT_SECONDS=300 \
  -v $KERNEL:/input/kernel:ro \
  -v $IMG:/input/sdcard.img:ro \
  -v $LOCAL/qemu-9.2.1:/opt/qemu921:ro \
  -v $ART:/evidence \
  -e FINAL_ARCH=$ARCH \
  $CONTEST_IMAGE bash -c '
set -euo pipefail
if test "\$FINAL_ARCH" = rv; then
  qemu_extra=(-machine virt -bios default -device virtio-blk-device,drive=x0,bus=virtio-mmio-bus.0 -device virtio-net-device,netdev=net -netdev user,id=net)
  qemu=/opt/qemu921/bin/qemu-system-riscv64
else
  qemu_extra=(-device virtio-blk-pci,drive=x0 -device virtio-net-pci,netdev=net0 -netdev user,id=net0)
  qemu=/opt/qemu921/bin/qemu-system-loongarch64
fi
set +e

timeout \"\$TRACE_TIMEOUT_SECONDS\" \$qemu \
  -L /opt/qemu921/share/qemu -kernel /input/kernel \
  -m 8G -nographic -smp 8 -snapshot \
  -drive file=/input/sdcard.img,if=none,format=raw,id=x0 \
  \"\${qemu_extra[@]}\" -no-reboot -rtc base=utc \
  2>&1 | tee /evidence/serial.log
qemu_status=\${PIPESTATUS[0]}
set -e
printf \"%s\n\" \"\$qemu_status\" > /evidence/qemu-status.txt
'" > "$ART/runner.log" 2>&1
RC=$?
set -e
echo "RUN_DONE rc=$RC qemu-status=$(cat "$ART/qemu-status.txt" 2>/dev/null) ART=$ART"
echo "--- verdict ---"
grep -c "STORAGE-CONTRACT-ALL-GREEN" "$ART/serial.log" 2>/dev/null || echo "NO-GREEN"
grep -c "STORAGE-CONTRACT-FAILURES" "$ART/serial.log" 2>/dev/null || echo "NO-FAIL-LINE"
grep "C11-SC.*FAIL" "$ART/serial.log" 2>/dev/null | head -12
