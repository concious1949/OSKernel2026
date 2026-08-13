#!/usr/bin/env bash
# C13 post-CAgent state-corruption focused runner (DIAGNOSTIC — never
# official).  Three-variant shortest repro:
#   nocagent       — cagent group absent (control; mirrors C11 where cagent
#                    never ran)
#   emptycagent    — cagent script = START/END markers only, zero workload
#   officialcagent — official cagent script untouched (full workload)
# Each run starts from a FRESH copy of the same pinned pristine official
# image (one-shot; common parent hash recorded), applies only the variant's
# debugfs delta, and runs the SAME C12 kernel + minimal zero-fill test
# (ftruncate_extend / zero_hole / pwrite_past_eof) as the buildstorm group.
#
# Fixed shape: QEMU 9.2.1, -m 8G -smp 8, -snapshot, 300 s cap, offline
# pinned container.  Host load / timeout / silent hang are classified
# separately and never counted as functional results.
#
# Usage: run-c13-post-cagent.sh rv|la nocagent|emptycagent|officialcagent [KERNEL]
# Env: KERNEL, LOG_ROOT, TIMEOUT_SECONDS (default 300).
# Exit: 0 = functional GREEN (variant control expectations hold: zero-fill
# ALL-GREEN); 1 = functional RED; 2 = preflight/env rejected; 3 = usage.

set -euo pipefail
ARCH="${1:-}"
VARIANT="${2:-}"
KERNEL="${3:-${KERNEL:-}}"
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
LOCAL="$ROOT/2026OSImage-Pub/.local"
ASSETS="$LOCAL/official-assets/b5ec6ef8"
BINARIES="${BINARIES:-$LOCAL/builds/c13-binaries-20260812}"
CONTEST_IMAGE="${CONTEST_IMAGE:-zhouzhouyi/os-contest:20260510}"
QEMU_ROOT="${QEMU_ROOT:-$LOCAL/qemu-9.2.1}"
LOG_ROOT="${LOG_ROOT:-$LOCAL/logs}"
COPY_ROOT="${COPY_ROOT:-$LOCAL/images/c13-postcagent}"
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-300}"
ALLOW_HOST_CONTENTION="${ALLOW_HOST_CONTENTION:-0}"
EXPECTED_IMAGE_MANIFEST="sha256:8d501be54f4d8391d53037ef4d0dba7463115d1ea796c8f157d5d07a87af8d58"
EXPECTED_IMAGE_CONFIG="sha256:60e9bfa0ecdc6be93d9beb6b1d249f34163b08e32e97f090590a93a92e9357ac"
RV_IMAGE_SHA256="d74e436522f5946ca17280a7a25f17dbb6604b71fe675bb8a021ce8e849b334c"
LA_IMAGE_SHA256="d1410544e677e11efb1c240be6ffb201c89d6de58c9675e73314a696e4cefdc5"
RV_QEMU_SHA256="bd581e3b0ff247d36c6d2cc36b60d677f1d8833188ef248cf77f04d2e4ad21d9"
LA_QEMU_SHA256="6715f6cea3aead8373ed957cbc016ecf4a3b355e1d9d8cb80a6dc4bfc4347d9c"

case "$VARIANT" in
  nocagent|emptycagent|officialcagent) ;;
  *) echo "usage: run-c13-post-cagent.sh rv|la nocagent|emptycagent|officialcagent [KERNEL]" >&2; exit 3 ;;
esac
case "$ARCH" in
  rv)
    PRISTINE_IMAGE="$ASSETS/work/images/sdcard-rv-pub.img"
    EXPECTED_IMAGE_SHA="$RV_IMAGE_SHA256"
    EXPECTED_QEMU_SHA="$RV_QEMU_SHA256"
    QEMU_NAME="qemu-system-riscv64"
    INSTALL="install-c13-$VARIANT-rv.debugfs"
    TEST_BIN="c13-zero-fill-test-rv"
    ;;
  la)
    PRISTINE_IMAGE="$ASSETS/work/images/sdcard-la-pub.img"
    EXPECTED_IMAGE_SHA="$LA_IMAGE_SHA256"
    EXPECTED_QEMU_SHA="$LA_QEMU_SHA256"
    QEMU_NAME="qemu-system-loongarch64"
    INSTALL="install-c13-$VARIANT-la.debugfs"
    TEST_BIN="c13-zero-fill-test-la"
    ;;
  *) echo "usage: run-c13-post-cagent.sh rv|la nocagent|emptycagent|officialcagent [KERNEL]" >&2; exit 3 ;;
esac

KERNEL="${KERNEL:-$ROOT/kernel-$ARCH}"
RUN_ID="c13-postcagent-$VARIANT-$ARCH-$(date -u +%Y%m%dT%H%M%SZ)"
ART="$LOG_ROOT/$RUN_ID"
IMGCOPY="$COPY_ROOT/$RUN_ID.img"

# --- host preflight (light diagnostic gate: load/mem/other-QEMU) ---
i1=$(awk '/^cpu / {print $5}' /proc/stat)
b1=$(awk '/^cpu / {print $2+$3+$4+$6+$7+$8}' /proc/stat)
sleep 10
i2=$(awk '/^cpu / {print $5}' /proc/stat)
b2=$(awk '/^cpu / {print $2+$3+$4+$6+$7+$8}' /proc/stat)
idle_pct=$(awk -v ia="$i1" -v ib="$i2" -v ba="$b1" -v bb="$b2" \
  'BEGIN{d=ib-ia+bb-ba; p=100; if (d>0) p=(ib-ia)*100.0/d; printf "%.1f", p}')
mem_avail=$(awk '/MemAvailable/ {printf "%.1f", $2/1048576}' /proc/meminfo)
load1="$(cut -d' ' -f1 /proc/loadavg)"
if ! awk "BEGIN{exit !($idle_pct >= 20)}"; then
  if [ "$ALLOW_HOST_CONTENTION" = 1 ]; then
    echo "WARN: CPU idle=$idle_pct% < 20%; continuing by explicit diagnostic override" >&2
  else
    echo "FAIL: CPU idle=$idle_pct% < 20%; preflight" >&2; exit 2
  fi
fi
if ! awk "BEGIN{exit !($mem_avail >= 8)}"; then
  echo "FAIL: MemAvailable=${mem_avail}G < 8G; preflight" >&2; exit 2
fi
if ! awk "BEGIN{exit !($load1 < 10)}"; then
  if [ "$ALLOW_HOST_CONTENTION" = 1 ]; then
    echo "WARN: load1=$load1 >= 10; continuing by explicit diagnostic override" >&2
  else
    echo "FAIL: load1=$load1 >= 10; preflight" >&2; exit 2
  fi
fi
if pgrep -f "qemu-system-riscv64|qemu-system-loongarch64" >/dev/null 2>&1; then
  echo "FAIL: another QEMU is in flight; preflight" >&2; exit 2
fi
echo "preflight OK: idle%=$idle_pct mem_avail=${mem_avail}G load1=$load1"

# --- pinned inputs ---
test -f "$KERNEL" || { echo "FAIL: kernel $KERNEL not found" >&2; exit 1; }
test -f "$PRISTINE_IMAGE" || { echo "FAIL: pristine image $PRISTINE_IMAGE not found" >&2; exit 1; }
test -f "$QEMU_ROOT/bin/$QEMU_NAME" || { echo "FAIL: QEMU 9.2.1 binary missing" >&2; exit 1; }
test -f "$SCRIPT_DIR/$INSTALL" || { echo "FAIL: install script missing: $INSTALL" >&2; exit 1; }
test -f "$BINARIES/$TEST_BIN" || { echo "FAIL: test binary missing: $BINARIES/$TEST_BIN" >&2; exit 1; }
[ "$(sha256sum "$PRISTINE_IMAGE" | cut -d' ' -f1)" = "$EXPECTED_IMAGE_SHA" ] || {
  echo "FAIL: pristine image SHA256 mismatch" >&2; exit 1; }
[ "$(sha256sum "$QEMU_ROOT/bin/$QEMU_NAME" | cut -d' ' -f1)" = "$EXPECTED_QEMU_SHA" ] || {
  echo "FAIL: QEMU SHA256 mismatch" >&2; exit 1; }
actual_image_id="$(docker image inspect --format '{{.Id}}' "$CONTEST_IMAGE" 2>/dev/null || true)"
case "$actual_image_id" in
  "$EXPECTED_IMAGE_MANIFEST"|"$EXPECTED_IMAGE_CONFIG") ;;
  *) echo "FAIL: contest image ID is $actual_image_id; expected pinned ID" >&2; exit 1 ;;
esac

[ -d "$ART" ] && { echo "FAIL: evidence dir $ART already exists" >&2; exit 1; }
mkdir -p "$ART" "$COPY_ROOT"

# --- fresh one-shot image copy (common parent = pristine) ---
cp --reflink=auto --sparse=always "$PRISTINE_IMAGE" "$IMGCOPY"
image_copy_sha="$(sha256sum "$IMGCOPY" | cut -d' ' -f1)"
test "$image_copy_sha" = "$EXPECTED_IMAGE_SHA" || {
  echo "FAIL: image copy SHA256 mismatch" >&2; exit 1; }

# Replay/clear the pristine ext4 journal before debugfs edits. Otherwise the
# guest mount can replay stale metadata over freshly injected inodes.
set +e
sg docker -c "docker run --rm --network none -v $IMGCOPY:/img.img:rw $CONTEST_IMAGE e2fsck -fy /img.img" \
  > "$ART/e2fsck.log" 2>&1
e2fsck_rc=$?
set -e
case "$e2fsck_rc" in
  0|1|2) ;;
  *) echo "FAIL: e2fsck rc=$e2fsck_rc before injection" >&2; exit 1 ;;
esac

# --- variant delta only (debugfs injection) ---
sg docker -c "docker run --rm --network none \
  -v $SCRIPT_DIR:/workspace/harness/final-2026:ro \
  -v $BINARIES:/artifacts:ro \
  -v $IMGCOPY:/img.img:rw \
  $CONTEST_IMAGE \
  debugfs -w -f /workspace/harness/final-2026/$INSTALL /img.img" \
  > "$ART/install.log" 2>&1 || {
  echo "FAIL: debugfs install ($INSTALL)" >&2; exit 1; }
installed_sha="$(sha256sum "$IMGCOPY" | cut -d' ' -f1)"
expected_test_bytes="$(stat -c '%s' "$BINARIES/$TEST_BIN")"
installed_test_bytes=0
for _ in 1 2 3 4 5 6 7 8 9 10; do
  installed_test_bytes="$(sg docker -c "docker run --rm --network none -v $IMGCOPY:/img.img:ro $CONTEST_IMAGE debugfs -R 'stat /glibc/$TEST_BIN' /img.img 2>/dev/null" | sed -n 's/.*Size:[[:space:]]*\([0-9][0-9]*\).*/\1/p' | head -1)"
  installed_test_bytes="${installed_test_bytes:-0}"
  [ "$installed_test_bytes" = "$expected_test_bytes" ] && break
  sleep 1
done
if [ "${installed_test_bytes:-0}" != "$expected_test_bytes" ]; then
  echo "FAIL: injected test binary size=${installed_test_bytes:-0}, expected=$expected_test_bytes" >&2
  exit 1
fi
# debugfs writes through the host page cache; force the image and metadata
# back to storage before handing the read-only image to QEMU.
sync
sleep 2

kernel_sha="$(sha256sum "$KERNEL" | cut -d' ' -f1)"
{
  echo "RUN_ID=$RUN_ID"
  echo "RUN_KIND=focused-c13-post-cagent (not official)"
  echo "CLASSIFICATION=diagnostic (pinned local image, never OJ-equivalent)"
  echo "ARCH=$ARCH"
  echo "VARIANT=$VARIANT"
  echo "KERNEL_SHA256=$kernel_sha"
  echo "PRISTINE_IMAGE_SHA256=$EXPECTED_IMAGE_SHA (common parent)"
  echo "IMAGE_COPY_SHA256=$image_copy_sha"
  echo "IMAGE_INSTALLED_SHA256=$installed_sha (variant delta only: $INSTALL)"
  echo "TEST_BIN_BYTES=$installed_test_bytes"
  echo "TEST_BIN=$TEST_BIN"
  echo "QEMU_SHA256=$(sha256sum "$QEMU_ROOT/bin/$QEMU_NAME" | cut -d' ' -f1)"
  echo "CONTEST_IMAGE=$CONTEST_IMAGE"
  echo "TIMEOUT_SECONDS=$TIMEOUT_SECONDS"
  echo "HOST_CONTENTION_OVERRIDE=$ALLOW_HOST_CONTENTION"
  echo "QEMU_SHAPE=-m 8G -smp 8 -snapshot (C13 fixed shape)"
  echo "STARTED=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
} > "$ART/run-metadata.txt"

set +e
sg docker -c "docker run --rm --network none --user \$(id -u):\$(id -g) \
  -e TRACE_TIMEOUT_SECONDS=$TIMEOUT_SECONDS \
  -e FINAL_ARCH=$ARCH \
  -e FINAL_QEMU_NAME=$QEMU_NAME \
  -v $KERNEL:/input/kernel:ro \
  -v $IMGCOPY:/input/sdcard.img:ro \
  -v $QEMU_ROOT:/opt/qemu921:ro \
  -v $ART:/evidence \
  $CONTEST_IMAGE bash -c '
set -euo pipefail
qemu=/opt/qemu921/bin/\$FINAL_QEMU_NAME
qemu_version=\"\$(\$qemu --version | sed -n 1p)\"
case \"\$qemu_version\" in
  *9.2.1*) ;;
  *) echo \"FAIL: expected QEMU 9.2.1, got: \$qemu_version\" >&2; exit 2 ;;
esac
if test \"\$FINAL_ARCH\" = rv; then
  qemu_extra=( -L /opt/qemu921/share/qemu -machine virt -bios default -device virtio-blk-device,drive=x0,bus=virtio-mmio-bus.0 -device virtio-net-device,netdev=net -netdev user,id=net )
else
  qemu_extra=( -L /opt/qemu921/share/qemu -device virtio-blk-pci,drive=x0 -device virtio-net-pci,netdev=net0 -netdev user,id=net0 )
fi
set +e
timeout \"\$TRACE_TIMEOUT_SECONDS\" \$qemu \
  -kernel /input/kernel -m 8G -nographic -smp 8 -snapshot \
  -drive file=/input/sdcard.img,if=none,format=raw,id=x0 \
  \"\${qemu_extra[@]}\" -no-reboot -rtc base=utc \
  2>&1 | tee /evidence/serial.log
qemu_status=\${PIPESTATUS[0]}
set -e
printf \"%s\n\" \"\$qemu_status\" > /evidence/qemu-status.txt
'" > "$ART/runner.log" 2>&1
RC=$?
set -e

{
  echo "RUN_DONE rc=$RC"
  echo "qemu-status=$(cat "$ART/qemu-status.txt" 2>/dev/null || echo '<missing>')"
} >> "$ART/run-metadata.txt"

# --- verdict: functional result only (wedges/timeouts classified separately) ---
serial="$ART/serial.log"
count_matches() {
  local pattern="$1"
  local count
  count="$(grep -c "$pattern" "$serial" 2>/dev/null || true)"
  printf '%s\n' "${count:-0}"
}
zf_green="$(count_matches 'C13-ZERO-FILL-ALL-GREEN')"
zf_fail="$(count_matches 'C13-ZERO-FILL-FAILURES')"
panics="$(count_matches 'panic:')"
cagent_start="$(count_matches 'OS COMP TEST GROUP START cagent')"
cagent_end="$(count_matches 'OS COMP TEST GROUP END cagent')"
group_end="$(count_matches 'OS COMP TEST GROUP END buildstorm-glibc')"
qemu_status="$(cat "$ART/qemu-status.txt" 2>/dev/null || echo '<missing>')"

echo "=== verdict ===" | tee "$ART/validator-verdict.txt"
echo "cagent_start=$cagent_start cagent_end=$cagent_end group_end=$group_end zf_all_green=$zf_green zf_failures_line=$zf_fail panics=$panics qemu_status=$qemu_status" | tee -a "$ART/validator-verdict.txt"
grep -E "C13-ZF" "$serial" 2>/dev/null | head -12 | tee -a "$ART/validator-verdict.txt" || true

functional=0
case "$VARIANT" in
  nocagent)
    [ "$cagent_start" -eq 0 ] || { echo "RED: nocagent variant still ran a cagent group" | tee -a "$ART/validator-verdict.txt"; functional=1; }
    ;;
  emptycagent|officialcagent)
    [ "$cagent_start" -eq 1 ] || { echo "RED: expected exactly one cagent group start, saw $cagent_start" | tee -a "$ART/validator-verdict.txt"; functional=1; }
    [ "$cagent_end" -eq 1 ] || { echo "RED: cagent group END missing" | tee -a "$ART/validator-verdict.txt"; functional=1; }
    ;;
esac
[ "$group_end" -eq 1 ] || { echo "RED: buildstorm (zero-fill) group END missing — wedged/truncated?" | tee -a "$ART/validator-verdict.txt"; functional=1; }
[ "$zf_green" -eq 1 ] || { echo "RED: C13-ZERO-FILL-ALL-GREEN missing" | tee -a "$ART/validator-verdict.txt"; functional=1; }
[ "$zf_fail" -eq 0 ] || { echo "RED: C13-ZERO-FILL-FAILURES present" | tee -a "$ART/validator-verdict.txt"; functional=1; }
[ "$panics" -eq 0 ] || { echo "RED: panics=$panics" | tee -a "$ART/validator-verdict.txt"; functional=1; }

if [ "$functional" -eq 0 ]; then
  echo "RUN_RESULT=GREEN RUN_ID=$RUN_ID (functional; variant=$VARIANT arch=$ARCH)"
  exit 0
fi
echo "RUN_RESULT=RED RUN_ID=$RUN_ID (functional; see $ART/validator-verdict.txt)"
exit 1
