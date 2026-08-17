#!/usr/bin/env bash
# C14 round-3 immediate run (user-authorized 2026-08-14): the low-load window
# requirement is CANCELLED for this single run.  Same run shape as
# c14-wait-and-run.sh's run section: RV, QEMU 9.2.1, 8 GiB, 8 vCPU, -snapshot,
# 3,000 s platform cap, disposable image (only /glibc/buildstorm_testcode.sh
# replaced).  The result is LOAD-CONTENDED diagnostic evidence ONLY — it is
# NOT performance evidence and NOT official acceptance evidence.  No auto
# re-run, ever.
#
# Usage:
#   KERNEL=/path/to/kernel-rv-c14diag RUN_ID=c14-diag-3000-<ts> \
#     ./c14-run-now.sh
#
# Evidence: LOG_ROOT/<RUN_ID>/{serial.log,serial.log.sha256,qemu-status.txt,
# run-metadata.txt,host-load.log,runner.log,analyzer-verdict.txt}
# Exit: 0 = run executed (qemu-status holds the result), 2 = config/preflight
# error.

set -euo pipefail
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
LOCAL="$ROOT/2026OSImage-Pub/.local"
ASSETS="$LOCAL/official-assets/b5ec6ef8"
CONTEST_IMAGE="${CONTEST_IMAGE:-zhouzhouyi/os-contest:20260510}"
QEMU_ROOT="${QEMU_ROOT:-$LOCAL/qemu-9.2.1}"
KERNEL="${KERNEL:-}"
LOG_ROOT="${LOG_ROOT:-$LOCAL/logs}"
RUN_ID="${RUN_ID:-c14-diag-3000-$(date -u +%Y%m%dT%H%M%SZ)}"
ART="$LOG_ROOT/$RUN_ID"
IMG="$LOCAL/images/c11-repro-rv.img"
IMG_SRC="$ASSETS/work/images/sdcard-rv-pub.img"
RV_IMAGE_SHA256="d74e436522f5946ca17280a7a25f17dbb6604b71fe675bb8a021ce8e849b334c"
SECS=3000
SAMPLE_SECS=30

test -n "$KERNEL" || { echo "FAIL: KERNEL= is required" >&2; exit 2; }
test -f "$KERNEL" || { echo "FAIL: kernel $KERNEL not found" >&2; exit 2; }
test -f "$IMG_SRC" || { echo "FAIL: official image $IMG_SRC not found" >&2; exit 2; }
[ -d "$ART" ] || mkdir -p "$ART"
test -f "$ART/serial.log" && { echo "FAIL: evidence dir $ART already contains a serial.log" >&2; exit 2; }

# --- disposable image (reuse the round-1 disposable if present) ---
if [ ! -f "$IMG" ]; then
  echo "creating disposable image: cp + e2fsck -fy + debugfs injection"
  cp --reflink=auto "$IMG_SRC" "$IMG"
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
  { echo "FAIL: disposable image is byte-identical to official (injection failed?)" >&2; exit 2; }

# --- start metrics (LOAD-CONTENDED run: record what the host looked like) ---
sample_once() {
  # echoes "<load1> <psi_some_avg10> <idle%> <memGiB> <qemu>"
  local psi_cpu i1 b1 i2 b2 idle_pct mem_avail qemu
  psi_cpu=$(awk -F'=' '/^some/ {print $2; exit}' /proc/pressure/cpu | cut -d' ' -f1)
  i1=$(awk '/^cpu / {print $5}' /proc/stat)
  b1=$(awk '/^cpu / {print $2+$3+$4+$6+$7+$8}' /proc/stat)
  sleep 10
  i2=$(awk '/^cpu / {print $5}' /proc/stat)
  b2=$(awk '/^cpu / {print $2+$3+$4+$6+$7+$8}' /proc/stat)
  idle_pct=$(awk -v ia="$i1" -v ib="$i2" -v ba="$b1" -v bb="$b2" \
    'BEGIN{d=ib-ia+bb-ba; p=100; if (d>0) p=(ib-ia)*100.0/d; printf "%.1f", p}')
  mem_avail=$(awk '/MemAvailable/ {printf "%.1f", $2/1048576}' /proc/meminfo)
  if pgrep -f "qemu-system-riscv64|qemu-system-loongarch64" >/dev/null 2>&1; then
    qemu=1
  else
    qemu=0
  fi
  echo "$(awk '{print $1}' /proc/loadavg) $psi_cpu $idle_pct $mem_avail $qemu"
}

start_s=$(sample_once)
started="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
{
  echo "RUN_ID=$RUN_ID"
  echo "RUN_KIND=diagnostic-c11-repro LOAD-CONTENDED (window requirement CANCELLED by user for this single run; NOT performance/acceptance evidence)"
  echo "DIAGNOSTIC_IMAGE=c11-repro-rv.img (official RV image, only /glibc/buildstorm_testcode.sh replaced; minibuild skipped)"
  echo "HOST_TIMEOUT_SECONDS=$SECS (platform cap 3000; -snapshot; 8 GiB; 8 vCPU)"
  echo "KERNEL_SHA256=$(sha256sum "$KERNEL" | cut -d' ' -f1)"
  echo "IMAGE_SHA256=$(sha256sum "$IMG" | cut -d' ' -f1)"
  echo "OFFICIAL_IMAGE_SHA256=$RV_IMAGE_SHA256"
  echo "CONTEST_IMAGE=$CONTEST_IMAGE"
  echo "QEMU_ROOT=$QEMU_ROOT"
  echo "CLASSIFICATION=LOAD-CONTENDED diagnostic — NOT performance, NOT official acceptance"
  echo "START_METRICS=load/psi_some10/idle%/memGiB/qemu: $start_s"
  echo "STARTED=$started"
} > "$ART/run-metadata.txt"

# --- host load/PSI/idle sampler (every $SAMPLE_SECS s during the run) ---
( while :; do
    local_psi=$(awk -F'=' '/^some/ {print $2; exit}' /proc/pressure/cpu | cut -d' ' -f1)
    local_mem=$(awk '/MemAvailable/ {printf "%.1f", $2/1048576}' /proc/meminfo)
    i1=$(awk '/^cpu / {print $5}' /proc/stat)
    b1=$(awk '/^cpu / {print $2+$3+$4+$6+$7+$8}' /proc/stat)
    sleep 10
    i2=$(awk '/^cpu / {print $5}' /proc/stat)
    b2=$(awk '/^cpu / {print $2+$3+$4+$6+$7+$8}' /proc/stat)
    local_idle=$(awk -v ia="$i1" -v ib="$i2" -v ba="$b1" -v bb="$b2" \
      'BEGIN{d=ib-ia+bb-ba; p=100; if (d>0) p=(ib-ia)*100.0/d; printf "%.1f", p}')
    echo "$(date -u +%FT%TZ) load=$(awk '{print $1}' /proc/loadavg) psi=$local_psi idle=$local_idle memGiB=$local_mem"
    sleep "$SAMPLE_SECS"
  done ) > "$ART/host-load.log" 2>&1 &
LOAD_PID=$!

# --- run (once) ---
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

# --- analyzer verdict (host-side, pure stdlib) ---
python3 "$SCRIPT_DIR/analyze-c14-serial.py" "$ART/serial.log" > "$ART/analyzer-verdict.txt" 2>&1 \
  || echo "analyzer failed (see above)" >> "$ART/analyzer-verdict.txt"

echo "DIAG_DONE exit=$DIAG_EXIT qemu-status=$(cat "$ART/qemu-status.txt" 2>/dev/null)"
echo "RUN_ID=$RUN_ID"
echo "VERDICT=$ART/analyzer-verdict.txt"
