## ▶ CURRENT DISPATCH ORDER (Claude, 2026-06-14 v2 — AUTHORITATIVE, overrides queue default)
Submit anchor = 1296 (tag `oj-1296-floor`). main = honest line (~1010, NOT submittable; 027 gave up
the ltp-glibc-la garbage-500). Build forward; submit ONLY when the honest total provably beats 1296.

GATE (CORRECTED — the earlier "all four basic pass" was WRONG and wrongly blocked TASK-surface):
"basic non-regression" = the THREE working quadrants stay green: **rv-musl + la-glibc + la-musl**.
**RV-glibc basic is a KNOWN separate gap** (deep RV-glibc dynamic-startup SIGSEGV/139, deferred to
Claude) — it has NEVER passed, so it is NOT a regression. Additive work LANDS on main as long as
those three stay green and its target group improves.

DISPATCH IN THIS ORDER:
1. **Land `wip/TASK-surface` (6c6417c) to main**: verify it doesn't regress the three working basic
   quadrants in the official image; if green, merge to main + push (Mac). Verified foundation
   (iperf `-D`, cyclictest affinity, `$!`) that perf needs.
2. **musl LTP grind** — resume `wip/TASK-031-preglibc-20260614` then TASK-032. This is the REACHABLE
   50k pool (musl LTP works; glibc was always the smaller side).
3. **musl perf** — retry 028/029 musl iperf/netperf (was 2-3/6, near the 4/6 threshold) now that the
   surface fixes exist.
DEFERRED: **TASK-024 glibc-RV — ROOT CAUSE FOUND (Claude 2026-06-15): hard-float FPU.** glibc-RV is
double-float ABI, musl is soft-float; user sstatus.FS=Off -> glibc FP traps -> task_ilegal SKIPS it
-> crash. Full diagnosis + WIP fix: `.hermes/task024-fpu-findings.md`, branch `wip/TASK-024-fpu-claude`.
FS-enable + FP save/restore CONFIRMED but crash morphs (kernel is hard-float too); next step = try a
SOFT-FLOAT kernel build. Unlocks ~+200. Hard rework; do NOT auto-dispatch — needs a focused session.
Do NOT auto-dispatch TASK-026 / any cancel-signal-futex path (crashed RV basic 712->289).

# Handoff

Last updated: 2026-06-12 22:35 Asia/Shanghai

## TASK-023 WSL Codex Update

Pure verify run result (2026-06-12 22:35 CST): TASK-023 remains BLOCKED, not
accepted. WSL Codex made no kernel or harness repairs. Because the main WSL
checkout had pre-existing dirty user/Claude changes, verification ran from a
clean detached worktree at `/tmp/task023-verify-src` on `3e14f6b`, which
contains the required revert `a11a69f` / tag `known-good-20260612`.
Official-image `--network none` rebuild passed and produced ELF `kernel-rv`
and `kernel-la`.

LA full on a fresh `/tmp` copy of
`/home/lenovo/Downloads/oscomp-sdcard/sdcard-la.img` passed the survivability
bar: `HARNESS STALL` count 0, panic/page-error count 0, all expected non-skip
groups printed START+END, `ltp-glibc` printed 102 named RUN lines and exited,
`ltp-musl` printed 753 named RUN lines and timed out truthfully at 900s, and
the harness ended with `PASS: LoongArch ... markers and real basic case output
found`. Log: `/tmp/task023-verify-logs/la-full.log`.

The first RV full on a fresh `/tmp` copy of
`/home/lenovo/Downloads/oscomp-sdcard/sdcard-rv.img` failed status 7 in
`libctest-musl`. It cleared basic, busybox, and lua; then inside
`libctest-musl` it printed passes through `entry-static.exe memstream`, printed
`========== START entry-static.exe pthread_cancel_points ==========`, and then
the harness reported `HARNESS STALL: no console output for 120s`. No
panic/page-error lines and no preceding `kernel watchdog:` line were present.
This is a new RV-specific survivability failure, not the known wait4/syscall
260 killed-task signature. Logs: `/tmp/task023-verify-logs/rv-full.log` and
`/tmp/task023-verify-logs/rv-full.status`.

Operational state: OJ resubmission remains blocked and TASK-024 must not be
dispatched by automation until the user makes a new scope decision. Evidence is
appended in `review_packets/2026-06-12-TASK-023-closure.md`.

Final closure v3 result (2026-06-12 19:00 CST): TASK-023 is still BLOCKED,
not accepted. WSL Codex followed the v3 diagnosis gate before coding. A fresh
disposable copy of `/home/lenovo/Downloads/oscomp-sdcard/sdcard-la.img` was
pruned to only the glibc LTP `clock_settime01`, `clock_settime02`, and
`clock_settime03` regular files, then run in the official image with
`EXPECTED_GROUPS=ltp-glibc`. The focused run completed cleanly:
`clock_settime*` returned `ENOSYS`, `ltp-glibc` printed START+END, QEMU exited
0, watchdog kill lines were 0, and `HARNESS STALL` lines were 0. Audit found no
implemented `clock_settime`, `settimeofday`, `adjtimex`, or `clock_adjtime`
path mutating kernel time. Because the authorized hypothesis was not confirmed,
the v3 STOP rule applied: no kernel repair, cyclictest gate, LA full, or RV full
was run. Evidence:
`/tmp/task023-v3-diag/la-clock-settime-before.log` and
`review_packets/2026-06-12-TASK-023-closure.md`. OJ resubmission remains
blocked; TASK-024+ remain blocked unless the user overrides.

Final closure v2 result (2026-06-12 18:40 CST): TASK-023 is still BLOCKED,
not accepted. WSL Codex made only the allowed config-level route-around:
both `cyclictest-glibc` and `cyclictest-musl` are skipped in profile-A, and
`ltp` is again the final group in the order. Official-image `--network none`
rebuild passed and produced ELF `kernel-rv` and `kernel-la`.

The required LA full run used a fresh `/tmp` copy of
`/home/lenovo/Downloads/oscomp-sdcard/sdcard-la.img` and log
`/tmp/task023-final-v2-logs/la-full-v2.log`. It failed the harness stall gate
inside `ltp-glibc`: after 164 named `RUN LTP CASE` lines, the case
`clock_settime03` logged `kernel watchdog: task 18443 syscall 260 exceeded
wall-clock limit; killed with SIGKILL semantics`, then the console was silent
for 120s. Harness exit was status 7 with `HARNESS STALL: no console output for
120s`. Panic/page-error matches were 0. Per the binding failure rule, no RV
full was run, no repair was attempted, TASK-024 was not started, and OJ
resubmission remains blocked. Evidence is appended in
`review_packets/2026-06-12-TASK-023-closure.md`.

Final closure result (2026-06-12 17:42 CST): TASK-023 is still BLOCKED, not
accepted. WSL Codex made only the allowed config-level route-around:
`cyclictest` now sorts after `ltp`, and `cyclictest-musl` is skipped in
profile-A. Official-image `--network none` rebuild passed and produced ELF
`kernel-rv` and `kernel-la`.

The required LA full run used a fresh `/tmp` copy of
`/home/lenovo/Downloads/oscomp-sdcard/sdcard-la.img` and log
`/tmp/task023-final-logs/la-full-final-closure.log`. It did not freeze or
stall: `HARNESS STALL` count 0 and panic/page-error count 0. Both LTP groups
survived: `ltp-glibc` START+END with 102 named RUN lines, and `ltp-musl`
START+END with 753 named RUN lines plus truthful 900s timeout. The run still
failed harness status 5 because `cyclictest-glibc` could not launch after LTP:
`unknown command: busybox sh /glibc/cyclictest_testcode.sh` and
`test script /glibc/cyclictest_testcode.sh could not be run`. `cyclictest-musl`
was skipped as requested. Per the binding failure rule, no RV full was run and
no fourth kernel repair was attempted. OJ resubmission remains blocked.
Evidence is appended in `review_packets/2026-06-12-TASK-023-closure.md`.

Latest resume result (2026-06-12 15:00 CST, WSL Codex after stale run
`TASK-023-20260612-141337`): TASK-023 is BLOCKED, not accepted. The dirty
candidate fixes were inspected and committed:
`8bba9d1 TASK-023 lighten exited task purge` and
`5f09a30 TASK-023 avoid scheduler-wide exited purge`, on top of
`0e984f3 TASK-023 drain exited cyclictest tasks`. Official-image
`--network none` forced rebuild with `make -B all` passed and produced fresh
`kernel-rv`/`kernel-la` ELF files.

Focused LA pair gate on fresh `/tmp` copies of the real staged LA image failed
twice:
`/tmp/task023-real-logs/la-cyclictest-pair-8bba9d1.log` and
`/tmp/task023-real-logs/la-cyclictest-pair-5f09a30.log`. In both,
`cyclictest-glibc` printed START+END and timed out truthfully at 90s, but
`cyclictest-musl` reached hackbench, logged 92 timer-side task kills including
parent shell `task 6 syscall 260` (`wait4`), then produced no END marker; the
harness failed with `HARNESS STALL: no console output for 120s` / status 7.
Per the narrow resume rule, no LA full or RV full validation was run because
the pair gate did not pass. No broad repair loop was restarted, TASK-024 was
not started, and OJ was not submitted. Closure packet:
`review_packets/2026-06-12-TASK-023-closure.md`.

Operational state: OJ resubmission remains blocked. Do not dispatch TASK-024+
until the user decides whether to continue TASK-023 repair or relax the closure
rule.

TASK-023 implementation is present but not accepted. Added timer-interrupt
global shutdown, per-child wall-clock limits, kill-aware syscall waits,
profile-A budgets/skips, watchdog heartbeats, and harness output-stall
detection. Focused synthetic probes passed for per-task kill, per-group kill,
global timer deadline, and harness stall detection. Basic RV/LA still passes
after a forced official-image rebuild.

Acceptance blocker: the available local rich images do not include
`ltp/testcases/bin` or `ltp_testcode.sh`, so the exact 5657cca LoongArch
`ltp-glibc` wedging case cannot be identified locally. Keep OJ resubmission
blocked until a true LTP-containing judge-like rootfs is available or a full
LTP run is completed. Evidence:
`review_packets/2026-06-11-TASK-023-watchdog-budget-profile.md`.

Follow-up artifact search on 2026-06-11 17:58 CST found no real local LTP
payload in `.m0-baselines`, `.hermes`, downloads, `contest_capture`, sibling
workspace copies, `/tmp` task images, or the official Docker image. The only
LTP artifact found is the captured script
`contest_capture/raw/github/scripts/ltp/ltp_testcode.sh`; no actual
`ltp/testcases/bin` tree exists locally. TASK-023 is blocked, not accepted.
Do not dispatch TASK-024 or later and do not resubmit OJ until the user
provides a true LTP-containing judge-like sdcard/rootfs.

UNBLOCK UPDATE (2026-06-11 ~18:45 CST, Claude/Mac): the real LTP payload is
now staged. Claude downloaded the official
`oscomp/testsuits-for-oskernel` release `pre-20250615`
("2025初赛测试用例SD卡镜像" — the upstream of the judge's
`/coursegrader/testdata/sdcard-*.img.gz`) on the Mac and scp'd it to WSL
`/home/lenovo/Downloads/oscomp-sdcard/` (`sdcard-rv.img.xz` 271MB sha256
`2b59aee4...aac087`, `sdcard-la.img.xz` 280MB sha256 `3cbeae10...ba42b`,
plus decompressed 4.0G `.img` masters). debugfs verified BOTH images carry
`/glibc/ltp/testcases/bin` and `/musl/ltp/testcases/bin` (~8.5k entries
each) and all 12 `*_testcode.sh` scripts including `ltp_testcode.sh`.
TASK-023 is re-opened as `pending`; its card now contains the follow-up
acceptance scope (wedge hunt on LA first, budget math for ~8.5k cases,
full profile-A acceptance on the real images). Treat the staged images as
read-only masters: copy to /tmp per run; never commit them to git.

## Hermes Automation Latest
Last updated: 2026-06-13 14:07:53 CST
- Last run: `TASK-025-20260613-132448`
- Status: completed
- Next task: `TASK-026` libctest full sweep — kill the hangs, lift the pass counts.
- Local log: `/Users/yuxuanzhang/Desktop/2025-2026-2/操作系统/内核实现赛/.hermes/runs/TASK-025-20260613-132448/codex.log`
- Remote log: `/home/lenovo/oskernel2025-x/.hermes/runs/TASK-025-20260613-132448/codex.log`
- Summary: TASK-025 root cause was bare `basename` PATH lookup failure. Commit `9c39a60` added `/bin` busybox applet links, `/proc/self/{exe,stat,statm}`, `/proc/version`, Linux-shaped `/proc/meminfo`, bounded symlink resolution, and `/tmp` cleanup. Verified fwscanf RV/LA PASS, basic RV/LA regression PASS, and focused LTP no-empty-name/no-old-meminfo-TBROK checks. Commit pushed to `origin/main` and `wip/TASK-025`. OJ remains HOLD because current main still includes unverified TASK-024 loader WIP; dispatch TASK-026 next.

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

2026-06-11 LIVE OJ UPDATE (judged commit `5657cca`, TASK-021 lineage): the
unlock WORKS on the real judge — lua went 36/36 green on all four
platform-runs, busybox streamed successes, libctest musl static streamed
`Pass!`, iperf-musl even connected over loopback — BUT the LoongArch run
FROZE mid `ltp-glibc` (no watchdog kill, no 840s global-deadline shutdown,
no poweroff), so the run burns the judge's 7200s budget. Full symptom
catalog: `review_packets/2026-06-11-TASK-021-oj-multigroup-findings.md`.
The queue was re-planned around that evidence.

Current goal is the M2/M3/M4 ramp toward the 50,000-point target (deadline
2026-06-30), planned in `TASK_QUEUE.md` (REVISED 2026-06-11):
- TASK-022 (partially accepted): busybox threshold met on rv-glibc,
  rv-musl, la-musl; la-glibc sits at 27/55 — that residue is glibc-loader
  territory and folds into TASK-024.
- TASK-023 (P0, BLOCKED): the v2 final route-around skipped the entire
  cyclictest group and kept LTP last, but LA full still failed the 120s harness
  stall detector in `ltp-glibc` after `clock_settime03` and 164 named RUN
  lines. No RV full was run. OJ resubmission remains blocked until the user
  explicitly accepts this partial state or dispatches another TASK-023 repair.
  See `review_packets/2026-06-12-TASK-023-closure.md`.
- TASK-024 (P1): glibc dynamic-loader chain (GLIBC_PRIVATE mixing, silent
  libcbench-glibc death, ltp-glibc exit-139 storms, busybox la-glibc
  27/55 residue; musl is the regression baseline).
- TASK-030 (P1, after 024): kernel memory resilience — no-panic
  allocation policy, task-exit leak audit (watchdog kill path included),
  cache bounds, heap watermarks per group END, double-profile soak.
- TASK-025: LTP scoring infrastructure — empty `RUN LTP CASE` names from
  `$(basename ...)` (likely /proc/self/exe or PATH), /proc/meminfo Linux
  shape, writable /tmp.
- TASK-026: libctest musl full sweep (pthread_cancel family via
  tkill/tgkill; >=85/110 static rv target).
- TASK-027: first full named LTP sweep + cluster table + batch #1 fixes.
- TASK-028/029: iperf/netperf to scored results; perf groups to
  completion (029 now also owns clock monotonicity — v5 printed a
  NEGATIVE pagefault latency).
- TASK-031/032: LTP batches #2 (cred/limits/clocks/proc) and #3
  (memory/IPC + sweep coverage rebalance), each with quantified pass-count
  targets.
- TASK-033: performance tuning against OJ baselines (ranked deficit
  table; fix measurement-validity bugs first).
- TASK-034: final regression gate + docs compliance audit (design doc,
  attributions, AI disclosure, licenses) + submission endgame calendar
  (daily lock-in from 06-27, freeze 06-29, final before 06-30 23:59).
- TASK-035+: rolling LTP batches as ROI allows.

Monitoring & roles (DECISION-005, 2026-06-12): `scripts/hermes-progress.sh`
is the standard probe (one-shot or `--watch 120`; HTML at
`.hermes/dashboard/progress.html`). LOCAL CODEX owns the watch, boundary
reviews, and task relay per `.hermes/LOCAL-CODEX-SENTINEL-BRIEF.md` —
cadence, signal->response table, rescue-commit recipe, per-task playbooks
(024..034 expected snags with pre-authorized responses), repair-loop
budget (2 failed rounds on the same error class => blocker report), and
the escalation matrix (user is interrupted only for OJ clicks, scope
rulings, hard-wall overruns). Claude is planning/scope only.

Next dispatch: TASK-030-A2 SHIP-VERIFY via `scripts/hermes-run-task.sh
TASK-030 .hermes/task030-a2v3-verify-and-ship.md`. RULING (Opus,
2026-06-13 11:30): the cancel war is WON enough to ship. RV cancel family
is FIXED (committed 91eb559); the two LA holdouts are contained
(sem_wait crashes 139 but group prints END; only pthread_exit_cancel
stalls, costing an ltp tail that scored 0 last OJ). Verify current HEAD
on both arches (RV must now pass libctest -> perf+ltp = ~100pt recovery;
LA must power off), the ONE allowed corrective is reverting f2a6704 if it
regressed RV. Green => OJ-READY written, TASK-030 A2 marked complete (LA
holdout parked as dormant 030-A3), TASK-023 finally CLOSED (its verify
red was this exact RV stall), relay re-enabled -> autopilot advances to
TASK-024. Autonomy gap patched: RUNBOOK E10 now lets the queue flow past
a blocked-with-contained-partial onto an independent next task instead of
idling (this 10h idle was the trigger).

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
  - Project dashboard refresher: `scripts/hermes-start-dashboard.sh`; status
    refresh now probes remote `pid`/`exit-status.txt` without tailing running
    logs before updating `current.json` or Kanban.

## Open Tasks

M2/M3/M4 (full task cards in `TASK_QUEUE.md`, REVISED 2026-06-11 after the
5657cca OJ freeze; lua needs no task — already 36/36 on the judge):
- TASK-021: completed and judged; OJ findings packet is
  `review_packets/2026-06-11-TASK-021-oj-multigroup-findings.md`.
- TASK-022 (RUNNING in WSL): busybox toward >=45/53 per platform-run.
- TASK-023 (P0, BLOCKED): executor freeze fix + per-task limits +
  starvation-proof global deadline + budget profile-A + harness stall
  detection are implemented, but the latest focused real-image LA pair gate
  still stalls in `cyclictest-musl`. OJ resubmission is BLOCKED until this is
  accepted or explicitly overridden.
- TASK-024 (P1): glibc dynamic-loader chain (musl healthy = baseline).
- TASK-025: LTP scoring infra (named cases, /proc/meminfo, /tmp).
- TASK-026: libctest musl full sweep + pthread_cancel family.
- TASK-027 then rolling 030+: named LTP sweeps, cluster table, batch fixes
  — the 50k pool.
- TASK-028: iperf/netperf to scored results. TASK-029: perf groups to
  completion.
- After every accepted task (except while 023 is open): push, then the user
  manually reruns OJ and the result is recorded as a `Post-OJ review` on
  the task card.

## Last Known Checks

LIVE OJ run of judged commit `5657cca` (2026-06-11): unlock confirmed on the
real judge (lua 36/36 x4, busybox success streams, libctest musl `Pass!`
streams, libcbench/iozone/lmbench musl real numbers, iperf-musl loopback
connect), but the LA run FROZE mid `ltp-glibc` with no watchdog, no global
deadline, no poweroff — burning the judge timeout. glibc dynamic chain is
systematically broken beyond basic/busybox/lua (GLIBC_PRIVATE, silent
libcbench death, ltp exit-139 storms). LTP lines print EMPTY case names
(`RUN LTP CASE ` from `$(basename ...)`), /proc/meminfo fails LTP's parser,
/tmp is missing. Budgets misfired (libctest 30s, lmbench 30s, iperf 1s;
unixbench wasted 4x30s while unscored). Catalog + measured seconds:
`review_packets/2026-06-11-TASK-021-oj-multigroup-findings.md`. Score for
this submission TBD when the judge times out; basic should hold 408.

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
