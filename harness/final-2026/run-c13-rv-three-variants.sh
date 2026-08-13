#!/usr/bin/env bash
# C13 step 2 orchestrator: run the RV three variants (nocagent,
# emptycagent, officialcagent) ONCE each, sequentially, only inside a quiet
# preflight window (the runner itself enforces idle%>=20, mem>=8G,
# load1<10, no other QEMU).  Retries the window up to ATTEMPTS times;
# preflight rejections (rc=2) are retried, any other runner failure stops.
# Results are recorded regardless of GREEN/RED — a RED is a functional
# result here, not an error.
set -u
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
KERNEL="${KERNEL:-$SCRIPT_DIR/../../kernel-rv}"
ATTEMPTS="${ATTEMPTS:-60}"
INTERVAL="${INTERVAL:-300}"
VARIANTS="${VARIANTS:-nocagent emptycagent officialcagent}"
LOG_ROOT="${LOG_ROOT:-$SCRIPT_DIR/../../2026OSImage-Pub/.local/logs}"

for v in $VARIANTS; do
    run=0
    for i in $(seq 1 "$ATTEMPTS"); do
        echo "[$(date -u +%H:%M:%SZ)] variant=$v attempt=$i/$ATTEMPTS load1=$(cut -d' ' -f1 /proc/loadavg) psi=$(grep -m1 '^some' /proc/pressure/cpu | cut -d' ' -f2)"
        KERNEL="$KERNEL" bash "$SCRIPT_DIR/run-c13-post-cagent.sh" rv "$v"
        rc=$?
        case "$rc" in
            0)
                echo "[$(date -u +%H:%M:%SZ)] variant=$v GREEN"
                run=1
                break
                ;;
            2)
                echo "[$(date -u +%H:%M:%SZ)] variant=$v preflight rejected; waiting ${INTERVAL}s"
                sleep "$INTERVAL"
                ;;
            *)
                echo "[$(date -u +%H:%M:%SZ)] variant=$v RED (functional result recorded)"
                run=1
                break
                ;;
        esac
    done
    if [ "$run" -eq 0 ]; then
        echo "[$(date -u +%H:%M:%SZ)] variant=$v NO_PREFLIGHT_WINDOW in $ATTEMPTS attempts"
        exit 3
    fi
    # brief settle between runs (journal/dirty pages)
    sleep 30
done
echo "[$(date -u +%H:%M:%SZ)] RV three variants complete; run dirs under $LOG_ROOT"
