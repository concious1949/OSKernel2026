# Handoff

Last updated: 2026-06-10 12:59 Asia/Shanghai

## Hermes Automation Latest
Last updated: 2026-06-10 12:59 CST
- Last run: `TASK-016-20260610-004709`
- Status: completed; OJ rerun has now returned a valid `0.0` score report.
- Next task: `TASK-017` is defined but blocked before execution because remote
  WSL SSH `lenovo@100.92.143.96:2222` is timing out. Retry Hermes dispatch when
  the endpoint is reachable. Do not auto-submit judge.
- Local log: `/Users/yuxuanzhang/Desktop/2025-2026-2/操作系统/内核实现赛/.hermes/runs/TASK-016-20260610-004709/codex.log`
- Remote log: `/home/lenovo/oskernel2025-x/.hermes/runs/TASK-016-20260610-004709/codex.log`
- Summary: TASK-016 fixed the OJ clean-checkout offline Cargo failure. Local
  `main` and `origin/main` were aligned at `8c7bddd` before the TASK-017 prep.
  The user reran OJ on 2026-06-10; compilation succeeded and both kernels booted,
  but total score is `0.0` because both outputs end with
  `No basic_testcode.sh found on root filesystem`. Local Codex attempted
  `scripts/hermes-run-task.sh TASK-017` at 12:56 CST, but dispatch failed before
  remote execution started due to SSH timeout.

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
`0.0`. Current goal is TASK-017: make the kernel/harness find and run
`basic_testcode.sh` under the judge's exact `sdcard-rv.img`/`sdcard-la.img`
QEMU command shapes after WSL SSH is reachable again; do not auto-submit judge.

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

M1 (full details in `TASK_QUEUE.md` TASK-007..012):
- TASK-017 is blocked before execution by remote WSL SSH timeout. It targets the
  OJ runtime failure where both architectures boot but cannot find
  `basic_testcode.sh` on the external sdcard root filesystem.

## Last Known Checks

TASK-016 verification reported that a fresh fixed clone in the official image,
with `--network none`, empty `CARGO_HOME`, no global git redirection, and no
Cargo git checkout cache, passed `make all`, produced ELF `kernel-rv` and
`kernel-la`, and both basic harnesses exited 0.
OJ rerun on 2026-06-10 compiled successfully and ran both QEMU commands. RISC-V
and LoongArch both printed `No basic_testcode.sh found on root filesystem`,
causing all basic cases and total score to be `0.0`.

## Do Not Repeat

- Do not re-scrape contest materials unless a source changes.
- Do not create placeholder kernels to make checks green.
- Do not revisit Starry/starry-next unless ByteOS hits a deeper blocker.
