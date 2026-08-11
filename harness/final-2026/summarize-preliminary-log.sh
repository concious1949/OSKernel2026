#!/usr/bin/env bash

set -euo pipefail

LOG_FILE="${1:?usage: summarize-preliminary-log.sh LOG_FILE}"
test -f "$LOG_FILE" || {
    echo "FAIL: log not found: $LOG_FILE" >&2
    exit 2
}

normalized="$(mktemp)"
trap 'rm -f "$normalized"' EXIT
tr -d '\r' < "$LOG_FILE" > "$normalized"

groups=(
    basic busybox lua libctest libcbench iozone lmbench cyclictest
    unixbench iperf netperf ltp
)

missing=0
for group in "${groups[@]}"; do
    for libc in glibc musl; do
        marker="$group-$libc"
        starts="$(grep -Fc "#### OS COMP TEST GROUP START $marker ####" "$normalized" || true)"
        ends="$(grep -Fc "#### OS COMP TEST GROUP END $marker ####" "$normalized" || true)"
        watchdog="$(grep -Ec "initproc watchdog: group $marker finished" "$normalized" || true)"
        printf 'PRELIMINARY_GROUP marker=%s starts=%s ends=%s watchdog=%s\n' \
            "$marker" "$starts" "$ends" "$watchdog"
        if [[ "$starts" -lt 1 || "$ends" -lt 1 ]]; then
            missing=1
        fi
    done
done

grep -E \
    "panic: '|skipped by profile|timed-out|truncated|could not be run|global deadline|No \*_testcode|PRELIMINARY_QEMU_STATUS=" \
    "$normalized" || true

if grep -Fq "panic: '" "$normalized"; then
    echo 'PRELIMINARY_PANIC_RESULT=DETECTED'
    exit 1
fi

if [[ "$missing" -ne 0 ]]; then
    echo 'PRELIMINARY_MARKER_RESULT=INCOMPLETE'
    exit 1
fi

echo 'PRELIMINARY_MARKER_RESULT=COMPLETE'
