#!/usr/bin/env bash
#
# OJ-candidate checkpoint: macOS Git-authority audit (run on macOS).
#
# The candidate tree is intentionally UNCOMMITTED until the user authorizes
# a commit+push, so a dirty worktree is EXPECTED and does not fail the
# audit. The script still rejects:
#   - merge conflict markers in any tracked file,
#   - staged content beyond what the user staged deliberately (staged
#     changes are reported; the audit flags merge-conflict states only),
# and verifies the frozen-candidate source markers. It never commits,
# pushes, or submits anything to the OJ.
#
# Usage (macOS):
#   REMOTE=<name> BRANCH=<branch> bash harness/final-2026/macos-git-authority-check.sh
#   (REMOTE/BRANCH are required for the ancestry check; without them the
#    ancestry check is reported as SKIPPED, not failed.)

set -u

FAILED=0
REMOTE="${REMOTE:-}"
BRANCH="${BRANCH:-}"

check() { # name condition
    if test "$2" = 0; then
        printf 'PASS: %s\n' "$1"
    else
        printf 'FAIL: %s\n' "$1"
        FAILED=1
    fi
}

test -d .git || { echo "FAIL: not a git checkout (run from the macOS authority worktree)"; exit 1; }

# Merge-conflict markers anywhere in tracked files = reject.
conflicts="$(git grep -l -E '^(<<<<<<<|=======|>>>>>>>)' -- ':!vendor/**' 2>/dev/null | head -5)"
check "no merge-conflict markers in tracked files" \
    $(test -z "$conflicts"; echo $?)

# Dirty worktree is expected; report it, do not fail on it.
dirty_count="$(git status --porcelain | wc -l | tr -d ' ')"
printf 'INFO: worktree has %s uncommitted path(s) (expected for the frozen candidate)\n' "$dirty_count"
printf 'INFO: staged-only paths:\n'
git diff --cached --name-only 2>/dev/null | sed 's/^/  staged: /'
printf 'INFO: untracked path count: %s\n' "$(git status --porcelain | grep -c '^??' || true)"

head_sha="$(git rev-parse HEAD 2>/dev/null || echo none)"
check "HEAD resolves ($head_sha)" $([ -n "$head_sha" ] && [ "$head_sha" != none ]; echo $?)
check "HEAD is on main" $(git rev-parse --abbrev-ref HEAD 2>/dev/null | grep -qx main; echo $?)

# Frozen-candidate source markers.
check "build.rs default heap is 256 MiB" \
    $(grep -q 'unwrap_or("0x1000_0000"' kernel/crates/runtime/build.rs; echo $?)
check "no LAST_SYSNO probe" \
    $(! grep -rq "LAST_SYSNO" kernel/kernel/src; echo $?)
check "no heartbeat probe" \
    $(! grep -rq "\[heartbeat\]" kernel/kernel/src; echo $?)
check "no nchunks probe" \
    $(! grep -rq "nchunks" kernel/kernel/src; echo $?)
check "no lwext4 malloc-fail probe string" \
    $(! grep -q "lwext4 malloc failed size" vendor/lwext4_rust-0.2.0/src/ulibc.rs; echo $?)
check "ext4fs EXT4_GLOBAL lock present" \
    $(grep -q "static EXT4_GLOBAL: Mutex<()>" kernel/filesystem/ext4fs/src/lib.rs; echo $?)
check "lwext4 block-pool bitmap is AtomicU16" \
    $(grep -q "AtomicU16" vendor/lwext4_rust-0.2.0/src/ulibc.rs; echo $?)
check "parked-thread wait reverted (no while exit_code loop in entry.rs)" \
    $(! grep -q "while self.task.exit_code().is_none()" kernel/kernel/src/user/entry.rs; echo $?)
check "stallprobe feature-gated (cfg in main.rs)" \
    $(grep -q '#\[cfg(feature = "stallprobe")\]' kernel/kernel/src/main.rs; echo $?)

# Branch ancestry: remote/branch MUST come from the environment.
if test -n "$REMOTE" && test -n "$BRANCH"; then
    if git rev-parse --verify "$REMOTE/$BRANCH" > /dev/null 2>&1; then
        base="$(git merge-base HEAD "$REMOTE/$BRANCH" 2>/dev/null || echo none)"
        printf 'INFO: merge-base HEAD..%s/%s = %s\n' "$REMOTE" "$BRANCH" "$base"
        check "$REMOTE/$BRANCH reachable from HEAD" $(git merge-base --is-ancestor "$REMOTE/$BRANCH" HEAD 2>/dev/null; echo $?)
    else
        printf 'WARN: %s/%s not present; run `git fetch %s %s` first\n' "$REMOTE" "$BRANCH" "$REMOTE" "$BRANCH"
        printf 'SKIP: ancestry check (missing remote ref — pass REMOTE/BRANCH env)\n'
    fi
else
    printf 'SKIP: ancestry check (REMOTE/BRANCH env not set — pass e.g. REMOTE=origin BRANCH=main)\n'
fi

printf '%s\n' 'INFO: after this audit passes, commit the frozen candidate with a meaningful message and trailers; push requires explicit user authorization (ordinary non-force push only). This script never commits, pushes, or submits to the OJ.'
exit "$FAILED"
