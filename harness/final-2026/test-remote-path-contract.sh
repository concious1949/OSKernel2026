#!/usr/bin/env bash

set -euo pipefail

root_dir="$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)"
canonical_mypc='/home/yxzhang/projects/oskernel-final-2026'
canonical_sirgroup='/data/users/yxzhang/projects/oskernel-final-2026'
canonical_cslab='/home/yxzhang/projects/oskernel-final-2026'

for required in "$canonical_mypc" "$canonical_sirgroup" "$canonical_cslab"; do
    grep -Fq "$required" "$root_dir/REMOTE_EXECUTION.md" || {
        echo "FAIL: REMOTE_EXECUTION.md misses $required" >&2
        exit 1
    }
done

for file in \
    "$root_dir/AGENTS.md" \
    "$root_dir/PLAN.md" \
    "$root_dir/tests/network/CSLAB_INSTRUCTIONS.md" \
    "$root_dir/harness/final-2026/buildstorm-sparse-fix.sh"; do
    if grep -Fq '/home/yxzhang/oskernel-final-2026-codex' "$file"; then
        echo "FAIL: active legacy codex path in $file" >&2
        exit 1
    fi
done

grep -Fq 'WORKDIR="${WORKDIR:-/home/yxzhang/projects/oskernel-final-2026}"' \
    "$root_dir/harness/final-2026/buildstorm-sparse-fix.sh" || {
    echo 'FAIL: BuildStorm helper default is not the cslab canonical path' >&2
    exit 1
}

echo 'PASS: active three-remote path contract'
