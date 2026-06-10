# Handoff

Last updated: 2026-06-10 18:20 Asia/Shanghai

## Hermes Automation Latest
Last updated: 2026-06-10 18:20 CST
- Last run: `TASK-018-20260610-162809`
- Status: completed locally; publication blocked.
- Next task: publish the local TASK-018 commit from an environment with GitLab
  HTTPS credentials. Do not auto-submit judge.
- Local log: `/Users/yuxuanzhang/Desktop/2025-2026-2/操作系统/内核实现赛/.hermes/runs/TASK-017-20260610-131953/codex.log`
- Remote log: `/home/lenovo/oskernel2025-x/.hermes/runs/TASK-017-20260610-131953/codex.log`
- Summary: TASK-017 landed and was pushed at `695ba9c`, but the user's real OJ
  rerun on 2026-06-10 around 15:53 +08:00 still scored `0.0`. TASK-018 found
  TASK-017's false green: the harness generated only flat `/basic_testcode.sh`,
  while available contest-like sdcard assets place `basic_testcode.sh` under
  `/glibc` and `/musl`. The kernel has been updated to discover one-level
  nested scripts and run them with the correct cwd.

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
`/musl/basic_testcode.sh`. The current goal is to finish TASK-018 verification,
commit, and publish if credentials are available; do not auto-submit judge.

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

M1 (full details in `TASK_QUEUE.md` TASK-007..018):
- TASK-018 is in final verification. It targets the OJ runtime failure where
  both architectures boot but cannot find `basic_testcode.sh` on the external
  sdcard root filesystem.

## Last Known Checks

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
