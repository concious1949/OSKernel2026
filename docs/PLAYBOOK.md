# Playbook - Final-Round Handoff

Updated 2026-08-11. This is an operational summary, not the live task queue.

## Start Here

For a normal development turn, read only:

1. `AGENTS.md` for non-negotiable rules and endpoint authority.
2. `PLAN.md` for the current verdict and only next task.
3. The one review packet routed by `PLAN.md`.

Do not load the historical plan or all review packets by default. When this
playbook and `PLAN.md` disagree, `PLAN.md` wins and this file must be corrected.

## Current Checkpoint

- C11 OJ trial `c3c8c4da` was submitted on 2026-08-11; result pending.
- Production kernels: RV `5528790d…`, LA `e3004499…`.
- Storage-contract target group: GREEN once per architecture.
- RV short-core: PROGRESS-GREEN/TIME-RED, no completion marker.
- Official BuildStorm/CAgent matrix and physical boards remain open.
- No automatic retry or speculative `main` update.

## Endpoint Rules

- Work only in `/data/users/yxzhang/projects/oskernel-final-2026` on sirgroup.
- sirgroup owns source edits, Git, trusted builds, QEMU, and pushes.
- Git metadata is external at
  `/data/users/yxzhang/.local/share/gitdirs/oskernel-final-2026.git`.
- Mac does not edit or use Git. Mutagen session
  `oskernel-final-2026--mac-backup` copies source one way from sirgroup to Mac.
- mypc and cslab are read-only archives; do not build or resume old sync sessions.
- `/data/users/yxzhang/oskernel2025-x` is bootstrap/fallback only.

## Evidence Rules

- QEMU 9.2.1 is the submission reference.
- Trusted builds use the pinned contest container offline.
- Official runs use 8 vCPUs, 8 GiB, official assets, snapshot mode, and exactly
  3,000 seconds total.
- Exit 124 or a missing completion marker is TIME-RED.
- Passing an old failure point is progress evidence, never a substitute for a
  completed marker.
- A target group may be GREEN while a following group fails; report both facts.
- Never weaken markers, clocks, concurrency, images, validators, or test lists.

## Development Loop

1. Confirm `pwd`, branch, HEAD, working-tree state, environment, and test input.
2. Record a deterministic red or an explicit contract gap.
3. Instrument the first unresolved boundary only; keep probes feature-gated.
4. Make the smallest shared fix and add a focused contract test.
5. Verify RV and LA according to risk, then run the cumulative gates.
6. Build production feature-off and scan for diagnostic strings.
7. Update the active packet and compact `PLAN.md` without exceeding 200 lines.
8. Commit and push a coherent `dev/*` checkpoint only with required authority.

## Known Landmines

- lwext4 C edits can be masked by stale tracked archives. `build.rs` must invoke
  `make musl-generic`; generated `liblwext4-*.a` files never enter a commit.
- lwext4 shares mount/cache state. `EXT4_GLOBAL` remains required, but it was
  never proven by itself to fix archive corruption.
- Legal sparse-file semantics include seek and write beyond EOF, zero holes,
  ftruncate extension, bounded MAP_SHARED writeback, and real flush behavior.
- Virtio direct DMA is safe only when every page in a slice is physically
  contiguous; first/last checks are insufficient.
- The known RV executor panic (`current_task()` missing after a later group) is
  separate from a target storage-contract pass.
- Host load can slow an official run, but the 3,000-second limit cannot be
  relaxed or relabeled.

## Git and Artifacts

- Develop on `dev/*`; reserve `main` for judged candidates.
- Stage explicit paths, never `git add -A` in the evidence-heavy worktree.
- Keep `.local`, targets, images, raw runs, snapshots, generated kernels, and
  generated `.a` files out of Git.
- Audit local skip-worktree entries with `git ls-files -v | rg '^S '`.
- Do not force push, hard reset, broad-clean, or auto-submit to the OJ.

## Result Classification

- Archive corruption recurs: resume C11 first-boundary diagnostics.
- BuildStorm and CAgent pass: close the remaining official matrix and repeats.
- Executor panic leads: reproduce and fix executor lifecycle only.
- Infrastructure failure: repair publication/input plumbing without calling it
  a kernel functional regression.

Historical M0, WSL, Hermes, preliminary ROI, and score-campaign lessons remain
in Git history and historical packets. They are provenance, not commands.
