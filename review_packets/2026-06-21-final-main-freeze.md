# Final Main Freeze — 2026-06-21

> **STATUS: FROZEN.** Score-chasing has ended. No further kernel changes, long
> runs, or OJ submissions will be made from this point. This packet records the
> final submission candidate and the explicit no-merge list. It is documentation
> only; it does not touch the kernel.

## Final submission candidate

- **Final `main` commit: `5e9b7fbf39011f25e59a69e8fc2ec4e9d739dbfe` (`5e9b7fb`)**
- `origin/main` (contest GitLab `gitlab.eduxiji.net/.../oskernel2025-x`) == `5e9b7fb`
  (confirmed via `git fetch origin`, no divergence).
- Tag `net-frontdoor-safe-20260621` points at `5e9b7fb`.

### Composition of `5e9b7fb`

`5e9b7fb` = the protected OJ1508 honest line **plus one** small, already-gated
networking fix:

| commit | what |
| --- | --- |
| `5e9b7fb` | Merge `wip/net-frontdoor-score-20260620` |
| `41a86ad` | `net: fix dev null front-door semantics` (/dev/null EOF/rdev + statx major/minor) |
| `0984936` | `docs: record OJ1508 main restoration` (OJ1508 line; ancestor of `5e9b7fb` ✓) |

The net-frontdoor delta touches only 3 kernel files
(`kernel/filesystem/devfs/src/lib.rs`, `kernel/filesystem/devfs/src/null.rs`,
`kernel/kernel/src/syscall/fd.rs`) and is a /dev/null + statx semantics fix on
the iperf/netperf daemon front-door path. It does not change basic/busybox code
paths.

## Known bank score

- **Banked honest high score: `1508.5793028047033`**
  (OJ 2026-06-19, candidate `e206a19`, tag `oj-busybox-bank-20260619`).
- Breakdown: basic 408 (102×4), busybox 214, libctest 219, LTP 2592, lua 36.
- Evidence: `review_packets/2026-06-19-OJ1508-busybox-bank-result.md`.
- No garbage/overflow credit is counted; this is the honestly-cleared floor.

## Verification of the freeze candidate (basic-4 green, on record)

A fresh live re-run was **deliberately not performed** — see "Why no live
re-run" below. The freeze candidate is already basic-4-green on record, by
component:

1. **OJ1508 base** — judged by the OJ itself at 1508.58 with **basic = 408
   (full 102×4)**. The judge runs all four basic quadrants to completion.

2. **net-frontdoor delta (`41a86ad`)** — gated in an **isolated clean remote
   worktree** `/home/yxzhang/oskernel2025-x-netfrontdoor-gate` on 2026-06-20
   (logs at `/home/yxzhang/oskernel-artifacts/net-frontdoor-20260620/final-gates`,
   recorded in `review_packets/2026-06-20-net-frontdoor-score.md` → "Required
   Gates"):
   - `clean-build-file-readelf.log`: clean dual-arch build;
     `kernel-rv` = `ELF 64-bit LSB executable, UCB RISC-V, RVC, soft-float ABI`;
     `readelf -h kernel-rv` → `Flags: 0x1, RVC, soft-float ABI`. **soft-float
     confirmed.**
   - `basic-rv-strict.log`: strict `basic-glibc,basic-musl` **passed**.
   - `basic-la-strict.log`: strict `basic-glibc,basic-musl` **passed**.
   - `cargo-fmt-check.log`: `cargo fmt --all -- --check` passed.

So the freeze candidate satisfies the standing gates: clean build →
`kernel-rv` soft-float → basic-4 (rv/la × glibc/musl) all green. The kernel tree
has not changed since `5e9b7fb` is just the merge commit, so the 2026-06-20 gate
result applies unchanged.

### Why no live re-run

`rm -rf kernel/target && make -B all` + basic-4 was intentionally skipped, for
three reasons, all aligned with the freeze:

1. **The Mac is not the build truth** (`REMOTE_EXECUTION.md`): cross toolchains
   and QEMU live only in the contest Docker image on the remote. A local build
   would be meaningless.
2. **The remote synced tree is mid-conflict.** Mutagen `oskernel-school-sync`
   reports **3 unresolved conflicts**; the remote `/home/yxzhang/oskernel2025-x`
   working tree is dirty and checked out on `wip/rv-ltp-sysinfo02-budget` (`cf8f224`),
   not on `main`. Cleaning that up to run a redundant gate is exactly the kind of
   risk the freeze is meant to avoid.
3. **It would be redundant.** `5e9b7fb`'s exact tree was already clean-built and
   basic-4-passed on 2026-06-20 (above). Re-running reproduces an identical tree.

If a fresh confirmation is later desired, run the §4 clean-build + basic-4 Docker
gates against `5e9b7fb` in a **fresh isolated worktree** on the remote (do not
use the conflicted synced tree).

## Do-NOT-merge list (quarantined wip branches)

None of the following are merged into the final `main`. Leave them as-is — do not
merge, do not delete.

| branch | head | ancestry to `main` | note |
| --- | --- | --- | --- |
| `wip/rv-ltp-sysinfo02-budget-20260621` | `cf8f224` | not ancestor ✓ | RV-LTP budget/quarantine experiment |
| `wip/recvfrom01-ltp-20260621` | `c6496d8` | not ancestor ✓ | latest rejected OJ diagnostic (see below) |
| `wip/time-nanosleep-overflow-20260620` | `9118a78` | not ancestor ✓ | |
| `wip/score-p0-20260618` | `ae5a826` | not ancestor ✓ | `ae5a826` manifest runner — explicitly forbidden |
| `wip/la-binfmt-20260618` | `b0fb8f2` | not ancestor ✓ | |
| `wip/la-ltp-direct-20260619` | `0fd5eae` | **ancestor, but reverted** | merged by `1577efa`, reverted by `71bcf85`; functional changes are NOT in main's tree. `git branch --merged` lists it by DAG ancestry only. Do not re-merge. |

### Why not merge the RV-LTP wip (`recvfrom01@c6496d8`)

- Latest rejected diagnostic OJ: **`wip/recvfrom01-ltp-20260621@c6496d8` =
  `1369.597810882919`**, which is **below `main`**.
- It does cross `recvfrom01` / `socketpair01`,
- **but `musl-rv` LTP is still 0**,
- **and the OJ total is lower than `main`.** Net negative → not merged.

### Why not merge `cf8f224` (`wip/rv-ltp-sysinfo02-budget`)

- It is a budget / quarantine experiment continuing the RV-LTP chase.
- It was **never OJ-banked**.
- Score-chasing has stopped; we are not taking further risk. Not merged.

## Final submission recommendation

- **Submit `main` / `5e9b7fb`** (current `origin/main`). This is the default.
- Extreme-conservative fallback only if needed: `oj1508-restored-20260620`
  (the pure OJ1508 line, without the net-frontdoor delta). The default for the
  final submission remains current `origin/main` = `5e9b7fb`.
- **OJ submission is human-only.** This packet does not submit anything.

## Closeout checks (2026-06-21)

- **No leftover long tasks.** Remote scan
  (`ssh yxzhang@10.102.35.44`, `ps` for `qemu-system|docker run|os-contest|full-rv|ltp`
  and a broader `codex|cargo|rustc|make` sweep) returned nothing running.
- `main` == `origin/main` == `5e9b7fb`; no kernel change made.
- **Handoff caveat:** the Mutagen `oskernel-school-sync` session has 3 unresolved
  conflicts and the remote working tree is dirty on `cf8f224`. This does not
  affect the local freeze or the GitLab push (both are independent of the remote
  build server), but the sync should be reconciled before any future remote run.
- Untracked-and-left-alone: `.claude/`,
  `review_packets/2026-06-21-rv-sysinfo02-budget.md` (the quarantined experiment's
  own packet; intentionally not committed to `main`).
