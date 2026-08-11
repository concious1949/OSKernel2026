#!/usr/bin/env bash
# Post-C11 verification step 8: ONE 2,400 s RV short-core with the fix1
# feature-off kernel, gated on load1 < 10 and the run-c11-repro-rv.sh host
# preflight (PSI cpu some avg10 < 10, CPU idle >= 20%, MemAvailable >= 8G,
# no other QEMU in flight). The runner runs QEMU synchronously; this script
# waits and retries on preflight rejections only (rc=2). No automatic
# 3,000 s rerun — a TIME-RED is recorded as such.
#
# Usage: KERNEL=/path/to/kernel-rv [ATTEMPTS=60] [INTERVAL=120] \
#        bash harness/final-2026/run-postc11-shortcore-rv.sh
#
# Exit: 0 = QEMU exited 0 (completion marker expected in serial.log);
#       3 = no preflight+load window in ATTEMPTS tries (no run started);
#       other = runner failure (see runner).
set -u
ATTEMPTS="${ATTEMPTS:-60}"
INTERVAL="${INTERVAL:-120}"
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)"
KERNEL="${KERNEL:-$ROOT/kernel-rv}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

test -f "$KERNEL" || { echo "FAIL: kernel $KERNEL not found" >&2; exit 1; }

for i in $(seq 1 "$ATTEMPTS"); do
    load1="$(cut -d' ' -f1 /proc/loadavg)"
    echo "[$(date -u +%H:%M:%SZ)] attempt $i/$ATTEMPTS: load1=$load1 $(grep -m1 '^some' /proc/pressure/cpu)"
    if awk "BEGIN { exit !($load1 < 10) }"; then
        RUN_ID="postc11-shortcore-2400-$(date -u +%Y%m%dT%H%M%SZ)"
        KERNEL="$KERNEL" RUN_ID="$RUN_ID" bash "$SCRIPT_DIR/run-c11-repro-rv.sh" 2400
        rc=$?
        case "$rc" in
            0)
                echo "[$(date -u +%H:%M:%SZ)] SHORTCORE_COMPLETE RUN_ID=$RUN_ID rc=0"
                exit 0
                ;;
            2)
                echo "[$(date -u +%H:%M:%SZ)] preflight rejected (rc=2); retrying in ${INTERVAL}s"
                sleep "$INTERVAL"
                ;;
            *)
                echo "[$(date -u +%H:%M:%SZ)] RUNNER_FAILED rc=$rc RUN_ID=$RUN_ID"
                exit "$rc"
                ;;
        esac
    else
        echo "[$(date -u +%H:%M:%SZ)] load1=$load1 >= 10; waiting ${INTERVAL}s"
        sleep "$INTERVAL"
    fi
done
echo "[$(date -u +%H:%M:%SZ)] NO_WINDOW in $ATTEMPTS attempts; stopping (no run started)"
exit 3
