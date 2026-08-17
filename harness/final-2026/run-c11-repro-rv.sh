#!/usr/bin/env bash
# C11 short-repro diagnostic runner (RV, DIAGNOSTIC — never official).
#
# Boots a disposable copy of the official RV image with ONLY
# /glibc/buildstorm_testcode.sh replaced by the C11 repro script (minibuild
# skipped; official rm target/$AXTGT, tg-xtask prebuild, and verbatim cargo
# xtask command kept) under the pinned contest container + QEMU 9.2.1,
# 8 GiB, 8 vCPU, -snapshot.
#
# Host preflight (DIAGNOSTIC gate, separate from official acceptance's
# quiet-window rule): CPU PSI some avg10 < 10, CPU idle >= 20%, MemAvailable
# >= 8 GiB, and no other QEMU in flight (pgrep -f; `pgrep -x` cannot match
# the 19-char qemu-system-riscv64 process name). load1 is NOT a gate:
# on this host it counts mostly-idle processes and stays 14-18 while real
# CPU pressure is near zero.
#
# One diagnostic run per invocation; a 2,400 s TIME-RED that never reached
# the corruption point is recorded as ENV-TIME-RED and is NOT followed by an
# automatic 3,000 s rerun (decision stays with the operator).
#
# Usage:
#   KERNEL=/path/to/kernel-rv RUN_ID=c11-repro-2400 ./run-c11-repro-rv.sh [2400|3000]
#
# Evidence: LOG_ROOT/<RUN_ID>/{serial.log,qemu-status.txt,run-metadata.txt,
# host-load.log,install.log}

set -euo pipefail
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
LOCAL="$ROOT/2026OSImage-Pub/.local"
ASSETS="$LOCAL/official-assets/b5ec6ef8"
CONTEST_IMAGE="${CONTEST_IMAGE:-zhouzhouyi/os-contest:20260510}"
QEMU_ROOT="${QEMU_ROOT:-$LOCAL/qemu-9.2.1}"
KERNEL="${KERNEL:-$ROOT/kernel-rv}"
LOG_ROOT="${LOG_ROOT:-$LOCAL/logs}"
RUN_ID="${RUN_ID:-c11-repro-$(date -u +%Y%m%dT%H%M%SZ)}"
SECS="${1:-2400}"
ART="$LOG_ROOT/$RUN_ID"
IMG="$LOCAL/images/c11-repro-rv.img"
IMG_SRC="$ASSETS/work/images/sdcard-rv-pub.img"
RV_IMAGE_SHA256="d74e436522f5946ca17280a7a25f17dbb6604b71fe675bb8a021ce8e849b334c"

case "$SECS" in
  2400|3000) ;;
  *) echo "FAIL: diagnostic length must be 2400 or 3000" >&2; exit 1 ;;
esac

# --- host preflight (diagnostic gate) ---
# CPU PSI some avg10 (pressure-stall percentage)
psi_cpu=$(awk -F'=' '/^some/ {print $2; exit}' /proc/pressure/cpu | cut -d' ' -f1)
# CPU idle from two /proc/stat samples (10 s apart; jiffies). Fields:
# cpu user nice system idle iowait irq softirq steal
i1=$(awk '/^cpu / {print $5}' /proc/stat)
b1=$(awk '/^cpu / {print $2+$3+$4+$6+$7+$8}' /proc/stat)
sleep 10
i2=$(awk '/^cpu / {print $5}' /proc/stat)
b2=$(awk '/^cpu / {print $2+$3+$4+$6+$7+$8}' /proc/stat)
idle_pct=$(awk -v ia="$i1" -v ib="$i2" -v ba="$b1" -v bb="$b2" \
  'BEGIN{d=ib-ia+bb-ba; p=100; if (d>0) p=(ib-ia)*100.0/d; printf "%.1f", p}')
# MemAvailable (GiB)
mem_avail=$(awk '/MemAvailable/ {printf "%.1f", $2/1048576}' /proc/meminfo)
if ! awk "BEGIN{exit !($psi_cpu < 10)}"; then
  echo "FAIL: PSI cpu some avg10=$psi_cpu >= 10; diagnostic preflight" >&2; exit 2
fi
if ! awk "BEGIN{exit !($idle_pct >= 20)}"; then
  echo "FAIL: CPU idle=$idle_pct% < 20%; diagnostic preflight" >&2; exit 2
fi
if ! awk "BEGIN{exit !($mem_avail >= 8)}"; then
  echo "FAIL: MemAvailable=${mem_avail}G < 8G; diagnostic preflight" >&2; exit 2
fi
if pgrep -f "qemu-system-riscv64|qemu-system-loongarch64" >/dev/null 2>&1; then
  echo "FAIL: another QEMU is in flight; diagnostic preflight" >&2; exit 2
fi
echo "preflight OK: psi_cpu_some10=$psi_cpu idle%=$idle_pct mem_avail=${mem_avail}G load1=$(cut -d' ' -f1 /proc/loadavg)"
test -f "$KERNEL" || { echo "FAIL: kernel $KERNEL not found" >&2; exit 1; }
test -f "$IMG_SRC" || { echo "FAIL: official image $IMG_SRC not found" >&2; exit 1; }
[ -d "$ART" ] && { echo "FAIL: evidence dir $ART already exists" >&2; exit 1; }
mkdir -p "$ART"

# --- disposable image (build once, reuse afterwards) ---
if [ ! -f "$IMG" ]; then
  echo "creating disposable image: cp + e2fsck -fy + debugfs injection"
  cp --reflink=auto "$IMG_SRC" "$IMG"
  # Proven sequence: clear the pending journal first, then inject (no
  # further e2fsck after the debugfs writes).
  sg docker -c "docker run --rm --network none -v $IMG:/img.img:rw \
    $CONTEST_IMAGE e2fsck -fy /img.img > /dev/null 2>&1" || true
  sg docker -c "docker run --rm --network none \
    -v $SCRIPT_DIR:/workspace/harness/final-2026:ro \
    -v $IMG:/img.img:rw \
    $CONTEST_IMAGE \
    debugfs -w -f /workspace/harness/final-2026/install-c11-repro.debugfs /img.img" \
    > "$ART/install.log" 2>&1
fi
test "$(sha256sum "$IMG" | cut -d' ' -f1)" = "$RV_IMAGE_SHA256" && \
  { echo "FAIL: disposable image is byte-identical to official (injection failed?)" >&2; exit 1; }

# --- run ---
{
  echo "RUN_ID=$RUN_ID"
  echo "RUN_KIND=diagnostic-c11-repro (not official)"
  echo "DIAGNOSTIC_IMAGE=c11-repro-rv.img (official RV image, only /glibc/buildstorm_testcode.sh replaced; minibuild skipped)"
  echo "HOST_TIMEOUT_SECONDS=$SECS"
  echo "KERNEL_SHA256=$(sha256sum "$KERNEL" | cut -d' ' -f1)"
  echo "IMAGE_SHA256=$(sha256sum "$IMG" | cut -d' ' -f1)"
  echo "OFFICIAL_IMAGE_SHA256=$RV_IMAGE_SHA256"
  echo "CONTEST_IMAGE=$CONTEST_IMAGE"
  echo "QEMU_ROOT=$QEMU_ROOT"
  echo "STARTED=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
} > "$ART/run-metadata.txt"

# host load sampler
( while :; do echo "$(date -u +%FT%TZ) $(cat /proc/loadavg)"; sleep 60; done \
  > "$ART/host-load.log" ) & LOAD_PID=$!

set +e
sg docker -c "docker run --rm --network none --user \$(id -u):\$(id -g) \
  -e TRACE_TIMEOUT_SECONDS=$SECS \
  -v $KERNEL:/input/kernel:ro \
  -v $IMG:/input/sdcard.img:ro \
  -v $QEMU_ROOT:/opt/qemu921:ro \
  -v $ART:/evidence \
  $CONTEST_IMAGE bash -c '
set -euo pipefail
qemu=/opt/qemu921/bin/qemu-system-riscv64
set +e
timeout \"\$TRACE_TIMEOUT_SECONDS\" \$qemu \
  -L /opt/qemu921/share/qemu -machine virt -kernel /input/kernel \
  -m 8G -nographic -smp 8 -bios default -snapshot \
  -drive file=/input/sdcard.img,if=none,format=raw,id=x0 \
  -device virtio-blk-device,drive=x0,bus=virtio-mmio-bus.0 -no-reboot \
  -device virtio-net-device,netdev=net -netdev user,id=net -rtc base=utc \
  2>&1 | tee /evidence/serial.log
qemu_status=\${PIPESTATUS[0]}
set -e
printf \"%s\n\" \"\$qemu_status\" > /evidence/qemu-status.txt
sha256sum /evidence/serial.log > /evidence/serial.log.sha256
'" > "$ART/runner.log" 2>&1
DIAG_EXIT=$?
set -e
kill "$LOAD_PID" 2>/dev/null || true
echo "DIAG_DONE exit=$DIAG_EXIT qemu-status=$(cat "$ART/qemu-status.txt" 2>/dev/null)"
echo "RUN_ID=$RUN_ID"
