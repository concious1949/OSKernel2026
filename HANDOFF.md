# Handoff

Last updated: 2026-06-11 08:55 Asia/Shanghai

## Hermes Automation Latest
Last updated: 2026-06-11 08:55 CST
- Last run: `TASK-020` in clean WSL worktree `/tmp/oskernel-task020`.
- Status: completed and published to GitLab.
- Base commit: `e8e8974` from `origin/main`.
- Published commit: `36efc5adb295186bbf764476c13ed36109f289b8`.
- Summary: TASK-020 root-caused the post-TASK-019 OJ zero score where both
  architectures printed `basic-glibc`/`basic-musl` markers and every
  `Testing <case> :` prologue but no per-case result output. The captured
  judge-like basic binaries are dynamic ELFs whose PT_INTERP values request
  `/lib...` or `/lib64...` loaders, while the sdcard stores loaders and libc
  under group-local `/glibc/lib` and `/musl/lib`. ByteOS ignored PT_INTERP and
  retried `libc.so` in cwd (`/glibc/basic` or `/musl/basic`), so every dynamic
  case failed before its own output and the old harness falsely accepted
  prologue-only logs. The fix resolves PT_INTERP through exact and group-local
  fallback paths, passes `./<program>` to the loader for bare relative exec
  paths, sets group-local `LD_LIBRARY_PATH`, removes a normal LoongArch
  shutdown false-panic, and hardens the harness to require complete per-case
  START/END output.

## Current Goal

M0 baseline diligence is complete, TASK-007 imported ByteOS into the contest
repo, TASK-008 vendored dependencies for offline official-image builds, and
TASK-009 wired top-level `make all` outputs `kernel-rv` and `kernel-la`.
TASK-013 made RISC-V basic green with real case execution. TASK-014 fixed the
LoongArch QEMU bus blocker so `kernel-la` reaches basic tests. TASK-015 fixed
the LoongArch `statx`/`fstat` ABI gap, so both RISC-V and LoongArch `basic` now
pass the official-image harness. TASK-016 fixed the clean-checkout offline Cargo
failure and was published to GitLab. TASK-012 is now completed as a pipeline
proof because OJ returned a valid completed score report, but the score is
`0.0`. TASK-017 attempted to fix judge sdcard discovery and was pushed to
GitLab, but the next real OJ rerun still returned `0.0` with the same
`No basic_testcode.sh found on root filesystem` symptom. TASK-018 identified
the mismatch as script location/layout, not virtio enumeration or partitioning:
root-only discovery missed nested `/glibc/basic_testcode.sh` and
`/musl/basic_testcode.sh`. TASK-018 commit `b3cf5a1` is now on GitLab main.
TASK-019 fixed the subsequent real OJ `basic-glibc` high-address page fault in
the local WSL worktree and verified full captured nested basic execution on
both architectures. Commit `5edbc79a5d548394ebb81bff4afd97016b6e0559` is now on
GitLab `main`. The user's later OJ rerun used judged source HEAD `dc9f1cb` and
no longer panicked; both RV and LA printed `basic-glibc`/`basic-musl` markers
and all `Testing <case> :` lines, but OJ still counted every basic case as
`pass=0`. TASK-020 fixed that local false green and verified real per-case
dynamic basic output on both architectures. Commit
`36efc5adb295186bbf764476c13ed36109f289b8` is now on GitLab `main`. Do not
auto-submit judge; wait for the user to rerun OJ manually.

NEW HANDOFF READERS: read `docs/PLAYBOOK.md` FIRST — it holds the hard-won
lessons (environment iron rules, the ByteOS unblock spell, landmines, submission
strategy). M1 task breakdown is in `TASK_QUEUE.md` (TASK-007..012).

Submission decision (2026-06-08): do NOT submit to the judge yet. ByteOS is now
imported, but repo root still has no `make all` -> `kernel-rv`/`kernel-la`.
Keep pushing to GitLab continuously; the first judge submission is TASK-012.

## Current State

- Contest materials are saved under `contest_capture/`.
- Workflow scaffold has been created.
- No git repository exists yet at the start of TASK-001.
- No baseline kernel exists.
- No real `kernel-rv` or `kernel-la` exists.
- Harness must fail until a real kernel exists.
- Git repository has been initialized locally.
- GitLab remote is set to
  `https://gitlab.eduxiji.net/T2026104229910571/oskernel2025-x.git`.
- First commit: `049822a` (`TASK-001 scaffold agent workflow`).
- Second commit: `3b99e29` (`TASK-003 record remote execution probe`).
- GitLab push now works using the explicit HTTPS username
  `T2026104229910571`.
- Remote GitLab had an existing `Initial commit` (`54e38bd`) with `README.md`.
  It was merged into local history with merge commit `fe2048e`, then pushed to
  `origin/main`.
- Remote WSL server is reachable at `ssh -p 2222 lenovo@100.92.143.96`, but
  Docker/QEMU are not currently available in remote PATH.
- Dedicated Mutagen sync session `oskernel-sync` now syncs this project to
  `/home/lenovo/oskernel2025-x`, including `.git`.
- Push workflow is documented in `GIT_WORKFLOW.md`.
- If Claude weekly quota is exhausted, local GPT-5.5 may temporarily perform
  Claude/Opus-style planning and review, with baseline/license/compliance
  decisions marked provisional unless user-confirmed.
- Claude strategy is now: fork a dual-architecture baseline, prefer
  Starry/starry-next family, use Rust, run RISC-V first and align LoongArch per
  test group, and score by ROI order.
- M0 static clone phase is done on remote under
  `/home/lenovo/oskernel2025-x/.m0-baselines/`.
- Official-image execution is available in remote WSL. Docker was installed
  there, and `zhouzhouyi/os-contest:20260510` was loaded by pulling the
  `linux/amd64` image on macOS and transferring it with `docker save | ssh
  docker load`.
- M0 dynamic baseline testing is complete. ByteOS builds and boots on both
  RISC-V and LoongArch in the official image after local dependency prefetch.
  Details are in `docs/m0-baseline-results.md`.

## Completed

- Captured contest requirement summary and test point information.
- Confirmed OJ task is `2026年OS内核实现赛-全国赛初赛`.
- Confirmed test suite source is `oscomp/testsuits-for-oskernel`, branch
  `pre-2025`, commit `3bcbbc06d2ebaee3d0d46e4d82a5617656685673`.
- Created workflow files: `PROJECT_GOAL.md`, `ACCEPTANCE_CRITERIA.md`,
  `TASK_QUEUE.md`, `AGENT_LOG.md`, `DECISION_LOG.md`, `HANDOFF.md`,
  `MODEL_ROUTING.md`, `CODEX_RULES.md`, `HERMES_RULES.md`, and
  `REMOTE_EXECUTION.md`.
- Created `review_packets/` and harness scaffold.
- Verified remote WSL basics: hostname `LAPTOP-AM2436B4`, x86_64, WSL2, `git`
  and `make` present.
- Created and verified Mutagen session `oskernel-sync`.
- Merged remote initial README commit and pushed local workflow history to
  GitLab `main`.
- Documented GitLab push/account workflow.
- Recorded Claude's strategy in `STRATEGY.md` and aligned workflow docs.
- Cloned M0 baseline candidates on remote and recorded commit hashes.
- Added `.m0-baselines/` to `.gitignore`.
- Installed Docker Engine in WSL and verified `hello-world`.
- Loaded official image `zhouzhouyi/os-contest:20260510` in WSL; image digest is
  `sha256:85dec949df7cef41fd03d30c6ad69f952204540e18d2c62bced9d2e262fef12d`.
- Cleaned the macOS copy of the official image after transfer.
- Ran first-pass M0 official-image probes:
  - `starry-next` is blocked by unavailable/private
    `Starry-OS/axprocess.git`.
  - `StarryOS` is blocked by missing `nightly-2026-02-25` toolchain/bootstrap.
  - `ByteOS` is blocked by missing `yq`, extra `rust-analyzer` bootstrap, and
    WSL GitHub dependency timeouts.
- Claude prefetched ByteOS git dependencies on macOS and copied
  `byteos-deps.tar.gz` to WSL; Codex added the missing `gkostka/lwext4`
  submodule dependency.
- Verified ByteOS RV `justbuild` exits 0 and `run` reaches `ByteOS:/#`.
- Verified ByteOS LA `justbuild` exits 0 and `run` reaches `ByteOS:/#`.
- Locked baseline: `Byte-OS/ByteOS`
  `06171525001d73f8660c9fb23b11690b32cefe3d`.
- TASK-007 imported ByteOS under `kernel/` and added
  `third_party/gkostka-lwext4` submodule. Attribution is in `NOTICE.md`; commit
  `51ac38c` records the ByteOS baseline attribution.
- Hermes dashboard integration exists:
  - Native Hermes dashboard: `http://127.0.0.1:9119/`
  - Project log dashboard: `.hermes/dashboard/index.html` generated by
    `scripts/hermes-update-dashboard.sh`
  - Kanban sync: `scripts/hermes-kanban-sync.sh`

## Open Tasks

M1 (full details in `TASK_QUEUE.md` TASK-007..020):
- Publish TASK-020 after commit if GitLab credentials are available, then wait
  for the user/manual OJ rerun. Do not auto-submit judge.

## Last Known Checks

TASK-020 verification completed locally in WSL:
- Official-image `--network none` `make -B all` succeeded and produced ELF
  `kernel-rv` and `kernel-la`.
- Captured judge-like RISC-V and LoongArch runs used
  `/home/lenovo/oskernel2025-x/.m0-baselines/starry-next/sdcard-riscv64.img`
  and `sdcard-loongarch64.img` copied to `/tmp`. Both passed with
  `basic-glibc`/`basic-musl` START/END markers plus real case output such as
  `========== START test_brk ==========`, `execve success.`, `getpid success.`,
  and `Hello operating system contest.` through `yield`.
- Exact existing `TIMEOUT_SECONDS=120 ./harness/run-rv.sh` and
  `TIMEOUT_SECONDS=120 ./harness/run-la.sh` passed with real per-case output.
- Synthetic prologue-only output failed the harness with exit 5.
- Synthetic dynamic-loader error output failed the harness with exit 5.
- Synthetic `kernel page error` output failed the harness with exit 5.
- Evidence packet:
  `review_packets/2026-06-10-TASK-020-dynamic-loader-basic-output.md`.

TASK-019 verification completed locally in WSL:
- Official image has no `/coursegrader/testdata/sdcard-*.img.gz`; reproduction
  used closest full captured assets from
  `/home/lenovo/oskernel2025-x/.m0-baselines/starry-next/`.
- Official-image `--network none` `make -B all` succeeded and produced ELF
  `kernel-rv` and `kernel-la`.
- Direct full sdcard QEMU commands for RISC-V and LoongArch both printed
  `basic-glibc` and `basic-musl` START/END markers plus all real
  `Testing <case> :` lines through `yield`, with no
  `0xfffffffe7ffffffe`/`0xfffffffe7ffffffc` panic.
- Exact existing `TIMEOUT_SECONDS=120 ./harness/run-rv.sh` and
  `TIMEOUT_SECONDS=120 ./harness/run-la.sh` passed after copying the captured
  full images to ignored fixed names `sdcard-rv.img` and `sdcard-la.img`.
- Harness panic/page-fault detection was checked with a synthetic
  `kernel page error` log and failed with exit 5.
- A clean-checkout archive build with empty `CARGO_HOME` and no network passed
  when using the official image's installed Rustup toolchain. A stricter probe
  with an empty `HOME` failed because rustup tried to download the pinned
  toolchain; that is not representative of the judge image, which provides the
  toolchain.

TASK-018 verification completed locally: clean-checkout official-image
`--network none` build with empty `CARGO_HOME` and no global git redirection
passed `make all`, produced ELF `kernel-rv` and `kernel-la`, and both
nested-layout harness runs exited 0 with exact `basic` markers and all required
case lines. Existing exact `TIMEOUT_SECONDS=120 ./harness/run-rv.sh` and
`run-la.sh` also passed by reusing validated nested fixed-name images. Direct
starry-next sdcard diagnostics now find nested scripts but hit a separate page
fault before the first case, so they are recorded as layout evidence rather than
this task's pass oracle. A local TASK-018 commit exists; push failed because
GitLab HTTPS credentials are unavailable in this non-interactive WSL session
after one TLS handshake failure and one username prompt failure.

## Do Not Repeat

- Do not re-scrape contest materials unless a source changes.
- Do not create placeholder kernels to make checks green.
- Do not revisit Starry/starry-next unless ByteOS hits a deeper blocker.
