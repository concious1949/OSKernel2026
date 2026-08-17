#!/usr/bin/env bash
# e572f6c BuildStorm campaign runner (DIAGNOSTIC — never official).
#
# 2026-08-16: derived from run-c12-cagent-first-nogate.sh for the
# review_packets/2026-08-16-buildstorm-e572f6c/ campaign (user plan:
# BuildStorm score execution).  Candidate = e572f6c feature-off kernels
# (RV 2ee3a8f3… / LA 5e3c5cff…).  Same OJ shape and pinned inputs as the
# base runner.  Differences, all marked diagnostic:
#   1. TIMEOUT_SECONDS may exceed the 3,000 s platform cap (the 436.2 OJ
#      RV log shows the platform itself ran 3,542 s and killed QEMU mid-
#      ax-posix-api without a stall/slow conclusion — this campaign needs
#      to observe PAST that point).  Every run whose outer cap != 3,000 s
#      is labeled DIAGNOSTIC-NON3000 in run-metadata.txt and must never be
#      called OJ-equivalent.
#   2. No /.loader_trace injection (the 436.2 OJ logs carry ZERO
#      [mmap-request] lines — official shape is trace-free).
#   3. STOP_ON_SIGSEGV=0 default: SIGSEGV storms do not stop the run early
#      (full-window observation; the C14b ONE-SHOTs used the same).
#
# Early host termination (watcher): once CAgent END + group (exited, code 0)
# + TOOLCHAIN_RESULT ok + MINIBUILD_RESULT ok are all present, the run is
# stopped RV after BUILDSTORM_BEGIN + TIMED_WINDOW s or LA after MINIBUILD ok
# + LA_GRACE s.  A panic:/EXEC-SLOT-MISS line stops immediately.  A natural
# QEMU exit (kernel shutdown) stops everything.
#
# Usage:
#   ARCH=rv|la is the positional argument.  Env: KERNEL, LOG_ROOT, RUN_ID,
#   TIMEOUT_SECONDS (default 4500, DIAGNOSTIC outer cap), TIMED_WINDOW
#   (default 4000), LA_GRACE (default 2400).  Run one arch at a time, never
#   in parallel with another QEMU.
#
# Evidence: LOG_ROOT/<RUN_ID>/{serial.log,serial.log.sha256,qemu-status.txt,
# run-metadata.txt,termination-reason.txt,host-load.log,runner.log,
# watcher.log,cagent-judge.json,validator-verdict.txt}
#
# Exit: 0 = validator GREEN; 1 = validator RED (or run failed before
# verdict); 2 = preflight rejected (no run started); 3 = usage.

set -euo pipefail
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
LOCAL="$ROOT/2026OSImage-Pub/.local"
ASSETS="$LOCAL/official-assets/b5ec6ef8"
CONTEST_IMAGE="${CONTEST_IMAGE:-zhouzhouyi/os-contest:20260510}"
QEMU_ROOT="${QEMU_ROOT:-$LOCAL/qemu-9.2.1}"
LOG_ROOT="${LOG_ROOT:-$LOCAL/logs}"
COPY_ROOT="${COPY_ROOT:-$LOCAL/images/c12-ojshape}"
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-4500}"
TIMED_WINDOW="${TIMED_WINDOW:-4000}"
LA_GRACE="${LA_GRACE:-2400}"
STOP_ON_SIGSEGV="${STOP_ON_SIGSEGV:-0}"
# 2026-08-17: optional QEMU monitor attachment.  CAPTURE_MONITOR=1 adds
# `-monitor unix:` and, when the stallprobe freeze marker
# (KERNEL-FREEZE-DETECTED) appears in the serial, saves `info cpus` +
# per-cpu `info registers` + `info virtio` to monitor-freeze.txt.  The run
# is marked MONITOR_TAGGED in run-metadata (an OJ-resource-shape
# diagnostic with an attached monitor — the official OJ command has NO
# monitor; never official).  The marker does NOT stop the run: a normal
# probe snapshot must not trigger the watcher; real panic:/EXEC-SLOT-MISS
# still stops immediately.
CAPTURE_MONITOR="${CAPTURE_MONITOR:-0}"
# C14 pivot: the LA SIGSEGV storm is FIXED — STOP_ON_SIGSEGV=0 (default 1)
# disables the watcher's immediate stop on [first-fault]/[SIGSEGV] so an
# OJ-shape run can reach the CAgent group END (capture behavior preserved
# by the default).
VALIDATOR="$SCRIPT_DIR/validate-c12-cagent-first.py"
JUDGE="$ASSETS/source/judge/judge_cagent-glibc.py"
EXPECTED_IMAGE_MANIFEST="sha256:8d501be54f4d8391d53037ef4d0dba7463115d1ea796c8f157d5d07a87af8d58"
EXPECTED_IMAGE_CONFIG="sha256:60e9bfa0ecdc6be93d9beb6b1d249f34163b08e32e97f090590a93a92e9357ac"
RV_IMAGE_SHA256="d74e436522f5946ca17280a7a25f17dbb6604b71fe675bb8a021ce8e849b334c"
LA_IMAGE_SHA256="d1410544e677e11efb1c240be6ffb201c89d6de58c9675e73314a696e4cefdc5"
RV_QEMU_SHA256="bd581e3b0ff247d36c6d2cc36b60d677f1d8833188ef248cf77f04d2e4ad21d9"
LA_QEMU_SHA256="6715f6cea3aead8373ed957cbc016ecf4a3b355e1d9d8cb80a6dc4bfc4347d9c"
OJ_CMD_REF_RV="qemu-system-riscv64 -machine virt -kernel kernel-rv -m 16G -nographic -smp 8 -bios default -drive file=sdcard-rv.img,if=none,format=raw,id=x0 -device virtio-blk-device,drive=x0,bus=virtio-mmio-bus.0 -no-reboot -device virtio-net-device,netdev=net -netdev user,id=net -rtc base=utc"
OJ_CMD_REF_LA="qemu-system-loongarch64 -kernel kernel-la -m 36G -nographic -smp 12 -drive file=sdcard-la.img,if=none,format=raw,id=x0 -device virtio-blk-pci,drive=x0 -no-reboot -device virtio-net-pci,netdev=net0 -netdev user,id=net0 -rtc base=utc"

ARCH="${1:-}"
case "$ARCH" in
    rv)
        QEMU_NAME="qemu-system-riscv64"
        PRISTINE_IMAGE="$ASSETS/work/images/sdcard-rv-pub.img"
        EXPECTED_IMAGE_SHA="$RV_IMAGE_SHA256"
        EXPECTED_QEMU_SHA="$RV_QEMU_SHA256"
        OJ_CMD_REF="$OJ_CMD_REF_RV"
        MONITOR_CPU_COUNT=8
        QEMU_CMD_LINE="qemu-system-riscv64 -machine virt -kernel kernel-rv -m 16G -nographic -smp 8 -bios default -drive file=sdcard-rv.img,if=none,format=raw,id=x0 -device virtio-blk-device,drive=x0,bus=virtio-mmio-bus.0 -no-reboot -device virtio-net-device,netdev=net -netdev user,id=net -rtc base=utc"
        ;;
    la)
        QEMU_NAME="qemu-system-loongarch64"
        PRISTINE_IMAGE="$ASSETS/work/images/sdcard-la-pub.img"
        EXPECTED_IMAGE_SHA="$LA_IMAGE_SHA256"
        EXPECTED_QEMU_SHA="$LA_QEMU_SHA256"
        OJ_CMD_REF="$OJ_CMD_REF_LA"
        MONITOR_CPU_COUNT=12
        QEMU_CMD_LINE="qemu-system-loongarch64 -kernel kernel-la -m 36G -nographic -smp 12 -drive file=sdcard-la.img,if=none,format=raw,id=x0 -device virtio-blk-pci,drive=x0 -no-reboot -device virtio-net-pci,netdev=net0 -netdev user,id=net0 -rtc base=utc"
        ;;
    *)
        echo "usage: run-c12-cagent-first.sh rv|la" >&2
        exit 3
        ;;
esac

KERNEL="${KERNEL:-$ROOT/kernel-$ARCH}"
RUN_ID="${RUN_ID:-c12-cagent-first-$ARCH-$(date -u +%Y%m%dT%H%M%SZ)}"
ART="$LOG_ROOT/$RUN_ID"
IMGCOPY="$COPY_ROOT/$RUN_ID.img"

# --- host preflight (LOAD-CONTENDED variant 2026-08-14: load1/PSI/idle/mem gates
# bypassed by user authorization for the execslot OJ-shape capture; the
# no-other-QEMU gate is retained) ---
if pgrep -f "qemu-system-riscv64|qemu-system-loongarch64" >/dev/null 2>&1; then
  echo "FAIL: another QEMU is in flight; preflight" >&2; exit 2
fi
echo "preflight OK (LOAD-CONTENDED: load gates bypassed by user authorization)"

# --- pinned inputs ---
test -f "$KERNEL" || { echo "FAIL: kernel $KERNEL not found" >&2; exit 1; }
test -f "$PRISTINE_IMAGE" || { echo "FAIL: pristine image $PRISTINE_IMAGE not found" >&2; exit 1; }
test -f "$QEMU_ROOT/bin/$QEMU_NAME" || { echo "FAIL: QEMU 9.2.1 binary missing" >&2; exit 1; }
test -x "$VALIDATOR" || { echo "FAIL: validator missing: $VALIDATOR" >&2; exit 1; }
test -f "$JUDGE" || { echo "FAIL: reference judge missing: $JUDGE" >&2; exit 1; }
[ "$(sha256sum "$PRISTINE_IMAGE" | cut -d' ' -f1)" = "$EXPECTED_IMAGE_SHA" ] || {
  echo "FAIL: pristine image SHA256 mismatch" >&2; exit 1; }
[ "$(sha256sum "$QEMU_ROOT/bin/$QEMU_NAME" | cut -d' ' -f1)" = "$EXPECTED_QEMU_SHA" ] || {
  echo "FAIL: QEMU SHA256 mismatch" >&2; exit 1; }
actual_image_id="$(docker image inspect --format '{{.Id}}' "$CONTEST_IMAGE" 2>/dev/null || true)"
case "$actual_image_id" in
    "$EXPECTED_IMAGE_MANIFEST"|"$EXPECTED_IMAGE_CONFIG") ;;
    *) echo "FAIL: contest image ID is $actual_image_id; expected pinned ID" >&2; exit 1 ;;
esac
case "$TIMEOUT_SECONDS" in
    ""|0|*[!0-9]*) echo "FAIL: TIMEOUT_SECONDS must be a positive integer" >&2; exit 3 ;;
esac
if [ "$TIMEOUT_SECONDS" -gt 3000 ]; then
  echo "NOTE: TIMEOUT_SECONDS $TIMEOUT_SECONDS > 3000 s platform cap — DIAGNOSTIC-NON3000 run (marked in run-metadata)"
fi

[ -d "$ART" ] && { echo "FAIL: evidence dir $ART already exists" >&2; exit 1; }
mkdir -p "$ART"
mkdir -p "$COPY_ROOT"

# --- fresh image copy (written directly, never -snapshot) ---
echo "copying pristine image to $IMGCOPY"
cp --reflink=auto --sparse=always "$PRISTINE_IMAGE" "$IMGCOPY"
image_copy_sha="$(sha256sum "$IMGCOPY" | cut -d' ' -f1)"
test "$image_copy_sha" = "$EXPECTED_IMAGE_SHA" || {
  echo "FAIL: image copy SHA256 mismatch ($image_copy_sha)" >&2; exit 1; }
# e572f6c campaign (2026-08-16): NO /.loader_trace injection — the 436.2
# OJ logs (Riscv输出/LoongArch输出) carry ZERO [mmap-request] lines, so the
# official shape is trace-free; this run verifies that shape.

kernel_sha="$(sha256sum "$KERNEL" | cut -d' ' -f1)"
qemu_sha="$(sha256sum "$QEMU_ROOT/bin/$QEMU_NAME" | cut -d' ' -f1)"
started="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
{
  echo "RUN_ID=$RUN_ID"
  echo "ARCH=$ARCH"
  echo "CLASSIFICATION=oj-shape-diagnostic (pinned local image vs OJ image markers PROVEN not fully identical; never official)"
  echo "KERNEL_SHA256=$kernel_sha"
  echo "IMAGE_SHA256=$image_copy_sha"
  echo "PRISTINE_IMAGE_SHA256=$EXPECTED_IMAGE_SHA"
  echo "QEMU_SHA256=$qemu_sha"
  echo "CONTEST_IMAGE=$CONTEST_IMAGE"
  echo "HOST_TIMEOUT_SECONDS=$TIMEOUT_SECONDS (platform cap 3000; >3000 = DIAGNOSTIC-NON3000)"
  if [ "$TIMEOUT_SECONDS" -gt 3000 ]; then
    echo "DIAGNOSTIC_NON3000=1 (outer cap $TIMEOUT_SECONDS s; never OJ-equivalent)"
  fi
  echo "TIMED_WINDOW_RV=$TIMED_WINDOW"
  echo "LA_GRACE=$LA_GRACE"
  echo "STOP_ON_SIGSEGV=$STOP_ON_SIGSEGV"
  echo "CAPTURE_MONITOR=$CAPTURE_MONITOR"
  if [ "$CAPTURE_MONITOR" = "1" ]; then
    echo "MONITOR_TAGGED=1 (OJ-resource-shape diagnostic with QEMU monitor attached; the official OJ command has no monitor — never official)"
  fi
  echo "STARTED=$started"
  echo "QEMU_CMD=$QEMU_CMD_LINE"
  echo "OJ_CMD_REF=$OJ_CMD_REF"
} > "$ART/run-metadata.txt"

# --- host load sampler ---
( while :; do echo "$(date -u +%FT%TZ) $(cat /proc/loadavg)"; sleep 60; done \
  > "$ART/host-load.log" ) & LOAD_PID=$!

CID_NAME="c12-cf-${ARCH}-$(date -u +%H%M%S)"
DIAG_EXIT=0

# --- watcher: early termination after required evidence ---
(
  set +u
  set +e
  exec 2>> "$ART/watcher.err"
  echo "$(date -u +%FT%TZ) watcher: STARTED" >> "$ART/watcher.log"
  required() {
    test -f "$ART/serial.log" || return 1
    grep -q "OS COMP TEST GROUP END cagent" "$ART/serial.log" || return 1
    grep -q "initproc watchdog: group cagent" "$ART/serial.log" || return 1
    grep -q "(exited, code 0)" "$ART/serial.log" || return 1
    # The OJ image emits TOOLCHAIN_RESULT/MINIBUILD_RESULT; the pinned local
    # images emit BUILDSTORM_TOOLCHAIN/BUILDSTORM_MINIBUILD. Accept both.
    { grep -q "TOOLCHAIN_RESULT status=OK" "$ART/serial.log" ||
      grep -q "BUILDSTORM_TOOLCHAIN ok" "$ART/serial.log"; } || return 1
    { grep -q "MINIBUILD_RESULT status=OK" "$ART/serial.log" ||
      grep -q "BUILDSTORM_MINIBUILD ok" "$ART/serial.log"; } || return 1
    return 0
  }
  stop_with() {
    echo "$(date -u +%FT%TZ) watcher: $1; killing container $CID_NAME" >> "$ART/watcher.log"
    docker kill "$CID_NAME" >/dev/null 2>&1 || true
    printf '%s\n' "$1" > "$ART/termination-reason.txt"
    exit 0
  }
  mark0=0
  seen_container=0
  stall_since=0
  # The watcher can start before docker creates the named container, so only
  # treat "container gone" as final once it was seen at least once.
  while :; do
    # Run finished naturally (container trap wrote qemu-status): stop watching.
    if test -f "$ART/qemu-status.txt"; then
      echo "$(date -u +%FT%TZ) watcher: run finished naturally; stopping watch" >> "$ART/watcher.log"
      exit 0
    fi
    if docker ps -a --format '{{.Names}}' | grep -qx "$CID_NAME"; then
      seen_container=1
    elif [ "$seen_container" = 1 ]; then
      echo "$(date -u +%FT%TZ) watcher: container gone; stopping watch" >> "$ART/watcher.log"
      exit 0
    fi
    if test -f "$ART/serial.log"; then
      # Guest-stall detector (armed only until required() completes): if the
      # serial stops growing for STALL_WINDOW s (default 600), the guest is
      # wedged (e.g. the intermittent pre-toolchain mount/exec stalls seen
      # at the OJ shape) — stop early instead of burning the 3,000 s cap.
      now_size="$(wc -c < "$ART/serial.log" 2>/dev/null || echo 0)"
      if ! required; then
        if [ "$now_size" = "$stall_since" ] && [ "$stall_since" != 0 ]; then
          if [ -f "$ART/.stall-start" ]; then
            stall_started="$(cat "$ART/.stall-start")"
            if [ $(( $(date +%s) - stall_started )) -ge "${STALL_WINDOW:-600}" ]; then
              stop_with "guest-stall-no-output"
            fi
          else
            echo "$(date +%s)" > "$ART/.stall-start"
          fi
        else
          stall_since=$now_size
          rm -f "$ART/.stall-start"
        fi
      else
        rm -f "$ART/.stall-start"
      fi
      if grep -Eq "panic:|EXEC-SLOT-MISS" "$ART/serial.log"; then
        stop_with "panic-detected"
      fi
      if required; then
        if [ "$ARCH" = rv ]; then
          if grep -q "BUILDSTORM_BEGIN mode=multi" "$ART/serial.log"; then
            [ "$mark0" = 0 ] && { mark0=$(date +%s); echo "$(date -u +%FT%TZ) watcher: timed-build window starts" >> "$ART/watcher.log"; }
            if [ $(( $(date +%s) - mark0 )) -ge "$TIMED_WINDOW" ]; then
              stop_with "required-evidence-plus-timed-window"
            fi
          fi
        else
          [ "$mark0" = 0 ] && { mark0=$(date +%s); echo "$(date -u +%FT%TZ) watcher: minibuild-ok grace starts" >> "$ART/watcher.log"; }
          # LA execslot/first-fault capture (2026-08-14): stop immediately
          # when the [first-fault] VMA/PTE record or the [SIGSEGV] storm
          # starts, so the decisive diagnostics are preserved without
          # burning the remaining cap.  C14 pivot: STOP_ON_SIGSEGV=0
          # (default 1) disables this early stop.
          if [ "${STOP_ON_SIGSEGV:-1}" = "1" ] && grep -q "\[first-fault\]\|\[SIGSEGV\]" "$ART/serial.log"; then
            stop_with "la-sigsegv-captured"
          fi
          if [ $(( $(date +%s) - mark0 )) -ge "$LA_GRACE" ]; then
            stop_with "required-evidence-plus-grace"
          fi
        fi
      fi
    fi
    sleep 5
  done
) & WATCH_PID=$!

# --- run (OJ shape, no -snapshot) ---
set +e
MONITOR_MOUNT=()
if [ "$CAPTURE_MONITOR" = "1" ]; then
  MONITOR_MOUNT=( -v "$SCRIPT_DIR/monitor-query.py:/monitor-query.py:ro" )
fi
docker run --rm --name "$CID_NAME" --network none --user "$(id -u):$(id -g)" \
  -e "FINAL_ARCH=$ARCH" \
  -e "FINAL_QEMU_NAME=$QEMU_NAME" \
  -e "TRACE_TIMEOUT_SECONDS=$TIMEOUT_SECONDS" \
  -e "CAPTURE_MONITOR=$CAPTURE_MONITOR" \
  -e "MONITOR_CPU_COUNT=$MONITOR_CPU_COUNT" \
  -v "$KERNEL:/input/kernel:ro" \
  -v "$IMGCOPY:/input/sdcard.img" \
  -v "$QEMU_ROOT:/opt/qemu921:ro" \
  -v "$ART:/evidence" \
  "${MONITOR_MOUNT[@]}" \
  "$CONTEST_IMAGE" bash -c '
set -euo pipefail
qemu=/opt/qemu921/bin/$FINAL_QEMU_NAME
qemu_version="$("$qemu" --version | sed -n "1p")"
case "$qemu_version" in
  *9.2.1*) ;;
  *) echo "FAIL: expected QEMU 9.2.1, got: $qemu_version" >&2; exit 2 ;;
esac
if test "$FINAL_ARCH" = rv; then
  qemu_args=( -L /opt/qemu921/share/qemu -machine virt -kernel /input/kernel -m 16G -nographic -smp 8 -bios default \
    -drive file=/input/sdcard.img,if=none,format=raw,id=x0 -device virtio-blk-device,drive=x0,bus=virtio-mmio-bus.0 \
    -no-reboot -device virtio-net-device,netdev=net -netdev user,id=net -rtc base=utc )
else
  qemu_args=( -L /opt/qemu921/share/qemu -kernel /input/kernel -m 36G -nographic -smp 12 \
    -drive file=/input/sdcard.img,if=none,format=raw,id=x0 -device virtio-blk-pci,drive=x0 \
    -no-reboot -device virtio-net-pci,netdev=net0 -netdev user,id=net0 -rtc base=utc )
fi
if test "${CAPTURE_MONITOR:-0}" = 1; then
  qemu_args+=( -monitor unix:/tmp/mon.sock,server,nowait )
fi
trap "printf \"143\\n\" > /evidence/qemu-status.txt; exit 143" TERM
set +e
# The pipeline runs in a subshell so the qemu (timeout) rc survives the
# tee (PIPESTATUS[0] inside the subshell; .qemu-rc is the single source of
# truth for qemu-status.txt — waiting on the pipeline alone would yield
# the status of tee).
( set +e; timeout "$TRACE_TIMEOUT_SECONDS" "$qemu" "${qemu_args[@]}" 2>&1 | tee /evidence/serial.log; \
  printf "%s\n" "${PIPESTATUS[0]}" > /evidence/.qemu-rc ) &
QEMU_PIPE=$!
# 2026-08-17: freeze-marker monitor capture.  On KERNEL-FREEZE-DETECTED,
# snapshot info cpus + per-cpu registers + info virtio.  The guest stays
# frozen after the marker (kernel wedged), so the monitor sees the same
# state; the capture does NOT stop the run.
MON_WATCH=
if test "${CAPTURE_MONITOR:-0}" = 1; then
  ( while :; do
      if test -f /evidence/qemu-status.txt; then break; fi
      if test ! -f /evidence/.monitor-done \
         && grep -qa "KERNEL-FREEZE-DETECTED" /evidence/serial.log 2>/dev/null; then
        touch /evidence/.monitor-done
        python3 /monitor-query.py "${MONITOR_CPU_COUNT:-0}" > /evidence/monitor-freeze.txt 2>&1 || true
        break
      fi
      sleep 2
    done ) &
  MON_WATCH=$!
fi
wait "$QEMU_PIPE"
rc="$(cat /evidence/.qemu-rc 2>/dev/null || printf '143')"
kill "$MON_WATCH" 2>/dev/null || true
wait "$MON_WATCH" 2>/dev/null || true
set -e
printf "%s\n" "$rc" > /evidence/qemu-status.txt
sha256sum /evidence/serial.log > /evidence/serial.log.sha256
' > "$ART/runner.log" 2>&1
DIAG_EXIT=$?
set -e
kill "$LOAD_PID" 2>/dev/null || true
# The watcher may still be polling if it never saw the container (docker run
# failed before creation) — stop it explicitly, then reap.
kill "$WATCH_PID" 2>/dev/null || true
wait "$WATCH_PID" 2>/dev/null || true
sleep 2

# --- finalize qemu status for watcher-terminated runs ---
# A natural clean exit (status 0) always wins; a watcher kill leaves the
# container TERM trap's 143 or no file at all, so force 143 there.
if [ -f "$ART/termination-reason.txt" ]; then
  current_status="$(cat "$ART/qemu-status.txt" 2>/dev/null || true)"
  if [ "$current_status" != "0" ]; then
    printf "143\n" > "$ART/qemu-status.txt"
    reason="$(cat "$ART/termination-reason.txt")"
    echo "terminated_by=$reason (qemu-status forced to 143)" >> "$ART/run-metadata.txt"
  fi
fi
{
  echo "DIAG_EXIT=$DIAG_EXIT"
  echo "qemu-status=$(cat "$ART/qemu-status.txt" 2>/dev/null || echo '<missing>')"
} >> "$ART/run-metadata.txt"

# --- reference judge + validator ---
python3 "$JUDGE" < "$ART/serial.log" > "$ART/cagent-judge.json" 2>"$ART/cagent-judge.err" \
  && echo "judge ok" >> "$ART/run-metadata.txt" \
  || echo "judge failed" >> "$ART/run-metadata.txt"

set +e
python3 "$VALIDATOR" \
  --serial "$ART/serial.log" \
  --metadata "$ART/run-metadata.txt" \
  --arch "$ARCH" \
  --qemu-status "$ART/qemu-status.txt" \
  --termination-reason "$ART/termination-reason.txt" \
  --judge "$JUDGE" | tee "$ART/validator-verdict.txt"
VALIDATOR_EXIT=${PIPESTATUS[0]}
set -e
if [ "$VALIDATOR_EXIT" -eq 0 ]; then
  echo "RUN_RESULT=GREEN RUN_ID=$RUN_ID"
  exit 0
fi
echo "RUN_RESULT=RED RUN_ID=$RUN_ID (see $ART/validator-verdict.txt)"
exit 1
