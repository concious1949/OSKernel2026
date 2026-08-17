#!/usr/bin/env bash
# Retry the C11 diagnostic preflight until it passes, then run the ONE
# 2,400 s diagnostic (the runner runs QEMU synchronously; this script waits).
# Preflight failures exit 2 from the runner and are retried; any other
# failure stops. No automatic 3,000 s rerun — a TIME-RED is recorded as
# ENV-TIME-RED and reported back.
set -u
ATTEMPTS="${ATTEMPTS:-30}"
INTERVAL="${INTERVAL:-120}"
KERNEL="${KERNEL:-/data/users/yxzhang/projects/oskernel-final-2026/2026OSImage-Pub/.local/builds/kernel-rv-c11diag-bcb5b36f51ad}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

for i in $(seq 1 "$ATTEMPTS"); do
    echo "[$(date -u +%H:%M:%SZ)] attempt $i/$ATTEMPTS: $(cut -d' ' -f1 /proc/loadavg) $(grep -m1 '^some' /proc/pressure/cpu)"
    RUN_ID="c11-diag-2400-$(date -u +%Y%m%dT%H%M%SZ)"
    KERNEL="$KERNEL" RUN_ID="$RUN_ID" bash "$SCRIPT_DIR/run-c11-repro-rv.sh" 2400
    rc=$?
    case "$rc" in
        0)
            echo "[$(date -u +%H:%M:%SZ)] DIAG_RUN_COMPLETE RUN_ID=$RUN_ID rc=0"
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
done
echo "[$(date -u +%H:%M:%SZ)] NO_PREFLIGHT_WINDOW in $ATTEMPTS attempts; stopping (no run started)"
exit 3
