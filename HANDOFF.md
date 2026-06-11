# Handoff

Last updated: 2026-06-11 18:30 Asia/Shanghai

## Hermes Automation Latest
Last updated: 2026-06-11 13:37 CST
- Last run: `TASK-021-20260611-102609`
- Status: completed
- Next task: `TASK-022` busybox group toward full pass.
- Local log: `/Users/yuxuanzhang/Desktop/2025-2026-2/操作系统/内核实现赛/.hermes/runs/TASK-021-20260611-102609/codex.log`
- Remote log: `/home/lenovo/oskernel2025-x/.hermes/runs/TASK-021-20260611-102609/codex.log`
- Summary: TASK-021 completed. Follow-up clean archive verification passed in
  official image `zhouzhouyi/os-contest:20260510` with `--network none` and an
  empty container-local `CARGO_HOME`: `make all` produced ELF `kernel-rv` and
  `kernel-la`. Commit and push remain pending until publication step.

## Current Goal

M1 IS CLOSED WITH A REAL SCORE. The user's OJ submission on 2026-06-11
08:56:45 (TASK-020 lineage, GitLab `main` at `37728d5`) returned
**Accepted, total score 408.0**: basic is FULL on all four platform-runs
(glibc/musl x rv/la, 102 each, all 32 cases). The whole M1 chain — offline
`make all` -> ELF `kernel-rv`/`kernel-la`, OJ compile, dual-arch boot, nested
sdcard discovery, dynamic-ELF execution via PT_INTERP, markers, clean
poweroff — is proven on the real judge.

Before TASK-021, every other group (busybox, lua, libctest, ltp, iozone,
lmbench, libcbench, cyclictest, iperf, netperf) scored 0 because
`kernel/kernel/src/tasks/initproc.rs` still filtered to `group == "basic"`.
TASK-021 removed that filter locally and verified full rich-image multigroup
runs. The OJ score page has no unixbench group, so unixbench gets no investment
beyond survivability unless later evidence changes that.

Current goal is the M2/M3/M4 ramp toward the 50,000-point target (deadline
2026-06-30), planned in `TASK_QUEUE.md`:
- M2 (TASK-022..025): make busybox (022), lua (023), and libctest
  static/dynamic (024/025) green now that TASK-021 safely unlocks all groups.
  Worth roughly ~1.1k pts total.
- M3 (TASK-026..027 + rolling batches): LTP. The only pool big enough for
  50k. First make the full sweep survivable with per-case watchdogs and a
  measured baseline (026), then batch-fix failure clusters (027, 030+),
  recalibrating against real OJ numbers each submission.
- M4 (TASK-028..029): loopback networking for iperf/netperf, then make the
  performance groups (iozone/lmbench/libcbench/cyclictest) emit real
  measurements — baseline-relative points start flowing once honest numbers
  print.

Next dispatch: TASK-022 via `scripts/hermes-run-task.sh TASK-022`. After every
accepted task: push to GitLab, then the user reruns OJ manually to lock in
points and keep the >=8-commit cadence. Never auto-submit the judge.

NEW HANDOFF READERS: read `docs/PLAYBOOK.md` FIRST — it holds the hard-won
lessons (environment iron rules, the ByteOS unblock spell, landmines,
submission strategy). M1 history is in `TASK_QUEUE.md` (TASK-007..020,
all completed); the live queue is M2/M3/M4 (TASK-021..029).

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

M2/M3/M4 (full task cards in `TASK_QUEUE.md`):
- TASK-021: completed locally; review packet is
  `review_packets/2026-06-11-TASK-021-multigroup-watchdogs.md`.
- TASK-022 (NEXT): busybox toward >=45/53 per platform-run.
- TASK-023: lua 36/36.
- TASK-024/025: libctest static then dynamic ramp (musl thread foundations
  that LTP reuses).
- TASK-026/027 then rolling 030+: LTP survivable sweep, baseline, and
  cluster batches — the 50k pool.
- TASK-028: iperf/netperf loopback. TASK-029: perf groups emit real numbers.
- After every accepted task: push, then the user manually reruns OJ and the
  result is recorded as a `Post-OJ review` on the task card.

## Last Known Checks

TASK-021 verification completed locally in WSL:
- Follow-up clean archive check passed after final edits: a fresh copy from
  `HEAD` plus the TASK-021 patch, with no preexisting build outputs, ran
  `make all` in official image `zhouzhouyi/os-contest:20260510` with
  `--network none` and empty container-local `CARGO_HOME`; `file` reported
  `kernel-rv` as RISC-V ELF and `kernel-la` as LoongArch ELF.
- Required official-image `--network none` command passed:
  `make all` produced ELF `kernel-rv` and `kernel-la`; `TIMEOUT_SECONDS=900
  ./harness/run-rv.sh` and `./harness/run-la.sh` both passed basic.
- Final rich-image multigroup reproductions passed for both architectures with
  `EXPECTED_GROUPS=basic-glibc,basic-musl,busybox-glibc,busybox-musl,lua-glibc,lua-musl,libctest-glibc,libctest-musl,libcbench-glibc,libcbench-musl,iozone-glibc,iozone-musl,lmbench-glibc,lmbench-musl,cyclictest-glibc,cyclictest-musl,unixbench-glibc,unixbench-musl,iperf-glibc,iperf-musl,netperf-glibc,netperf-musl`.
- Final logs contain no `panic`, `kernel page error`, or page-fault failure
  lines. Busybox and lua emitted real `testcase ... success|fail` lines.
- Measured timings, budgets, image inventory, and first unlocked failures are
  in `review_packets/2026-06-11-TASK-021-multigroup-watchdogs.md`.

OJ submission 2026-06-11 08:56:45 +08:00 (GitLab `main` `37728d5`,
TASK-020 lineage): **Accepted, total 408.0.** basic 102/102/102/102 across
glibc-la/glibc-rv/musl-la/musl-rv; all other groups 0 because initproc still
runs only `basic` (see Current Goal). Compile log clean on both arches; run
window 08:57:13-08:59:54 (+08:00), well inside the judge budget.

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
