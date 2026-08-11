#!/usr/bin/env bash

set -euo pipefail

script_dir="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
tmp_root="$(mktemp -d "${TMPDIR:-/tmp}/official-runner-paths.XXXXXX")"
trap 'rm -rf "$tmp_root"' EXIT HUP INT TERM

asset_root="$tmp_root/assets"
outside_root="$tmp_root/outside"
mkdir -p "$asset_root/logs" "$outside_root"
ln -s "$outside_root" "$asset_root/logs/escape"

set +e
output="$({
    OFFICIAL_ASSET_ROOT="$asset_root" \
        ALLOW_DIAGNOSTIC_IMAGE=1 \
        LOG_ROOT="$asset_root/logs/escape" \
        RUN_ID=symlink-escape \
        KERNEL="$tmp_root/missing-kernel" \
        "$script_dir/run-official-final.sh" rv
} 2>&1)"
status=$?
set -e

test "$status" -ne 0 || {
    echo "FAIL: symlink escape probe unexpectedly succeeded" >&2
    exit 1
}
if ! grep -Fq 'FAIL: LOG_ROOT must resolve under' <<<"$output"; then
    printf '%s\n' "$output" >&2
    echo "FAIL: runner did not reject a LOG_ROOT symlink escape" >&2
    exit 1
fi
test ! -e "$outside_root/symlink-escape" || {
    echo "FAIL: runner created evidence outside the asset root" >&2
    exit 1
}

echo "PASS: LOG_ROOT symlink escape rejected"
