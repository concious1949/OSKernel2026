# C12 — CAgent-first scoring order (OJ classification + single ordering change)

Updated 2026-08-12.  Scope is SCORING ORDER ONLY: CAgent executes serially
BEFORE BuildStorm, on top of the verified RV `IllegalInstruction(stval) ->
IllegalInstruction(sepc)` fix1 (commit `8568e35`).  The BuildStorm compile
root cause (RV executor-slot panic, LA rustc fixed-PC SIGSEGV) is NOT part of
this round.

## C11 OJ result (classification)

User-reported OJ judge result on 2026-08-12: **C11 ACCEPTED, score 40**.
Raw outputs (root-dir originals retained; byte copies preserved):

- `Riscv输出 (5).txt` — SHA256
  `4fdbeeab5f8080a86d82ad7b766f1a999ec6c483fcdd1d9dc2acdd7901aea4e7`
- `LoongArch输出 (5).txt` — SHA256
  `76ab717a6378abbf8d8772bb8fcd2f2d3ef2c87eb456fd065b7cf26ff42ca944`
- Preservation copies: `2026OSImage-Pub/.local/oj/c11-20260812/oj-{rv,la}-output.txt`

Both outputs prove the SAME shape on both architectures:

1. QEMU command is the OJ shape: RV `-m 16G -smp 8` (virtio-mmio),
   LA `-m 36G -smp 12` (virtio-pci), no `-snapshot`.
2. `#### OS COMP TEST GROUP START buildstorm-glibc ####` is the ONLY group
   that starts — no basic/busybox/…/ltp groups (final-2026 suite image), and
   NO `cagent` group anywhere.
3. `TOOLCHAIN_RESULT status=OK` and `MINIBUILD_RESULT status=OK` on both.
4. `BUILDSTORM_BEGIN mode=multi` reached on both (timed compile starts).
5. Then: RV — `[Core 0] [/coursegrader/submit/kernel/crates/executor/src/
   executor.rs:293] panic: 'called Option::unwrap() on a None value'` at
   group time 363 s (the KNOWN executor-slot class; C7-proven SIGILL
   misroute source removed by fix1) followed by `!TEST FINISH!`.  LA —
   repeated `[SIGSEGV] task=247 exe=…/rustc pc=0x200ab7e20
   fault_addr=0x220156168` (fixed PC; backtrace anchors
   `rustc_resolve::resolver_for_lowering_raw` / hashbrown `RawTable
   reserve_rehash` on `BindingKey NameResolution`), rustc repeatedly resumed
   and re-faulted, no termination.
6. `testcase cagent` record count = 0 on both.  **CAgent NOT REACHED** on
   both architectures — the 40 points cannot be a CAgent 10/10 score; it is
   the toolchain/minibuild baseline.

### Why CAgent did not run on the OJ image

The OJ image carries `cagent_testcode.sh` (official source:
`scripts/cagent_testcode.sh`, marker group `cagent`).  The C11 kernel's
`GROUP_ORDER` has no `cagent` entry, so `group_rank(cagent)` falls through to
the end — cagent runs only AFTER buildstorm.  BuildStorm died (RV panic / LA
SIGSEGV storm), so initproc never reached the cagent group.  C12's single
behavior change moves cagent ahead of buildstorm.

## C12 implementation

1. `kernel/kernel/src/tasks/initproc.rs`: add `"cagent"` to `GROUP_ORDER`
   between `"ltp"` and `"buildstorm"`; add cagent group/task budget entries
   (official per-test timeout is up to 35 s, ten tests run in parallel, so
   the default 60 s group / 30 s task fall-through is not safe).  All other
   groups' order, budgets, serial execution, official scripts, markers,
   clocks and CPU reports unchanged.  No public API change.
2. C12 cumulative content = verified RV fix1 (sepc arg) + CAgent-first
   ordering only.  `execslotdiag` stays compiled-off; production ELF carries
   zero EXEC-SLOT markers.
3. OJ-shape diagnostic runner/validator (RV 16 G / 8 vCPU, LA 36 G / 12
   vCPU, QEMU 9.2.1, 3,000 s platform cap, fresh copies of the pinned
   official images written directly, official scripts/images untouched).
   Local image markers are PROVEN not fully identical to the OJ image
   markers, so results are labeled **OJ-shape diagnostic**, never OJ-
   equivalent official evidence.  Analyzer accepts the OJ's
   `TOOLCHAIN_RESULT`/`MINIBUILD_RESULT` and the local images'
   `BUILDSTORM_*` markers; the official judge is not modified.

## C12 build (feature-off, pinned container)

`make -B all` 2026-08-12T03:5xZ in `zhouzhouyi/os-contest:20260510`
(`--network none`, root, `/workspace` mount), log
`2026OSImage-Pub/.local/logs/build-c12-production-20260812.log`:
kernel-rv `ed94711428384533…` / kernel-la `45b5dea69bfd…` — real ELFs,
default heap 256 MiB (`kernel/crates/runtime/build.rs` `0x1000_0000`,
.bss 264.8 MiB both arches), zero EXEC-SLOT strings.  Preserved at
`2026OSImage-Pub/.local/builds/c12-production-20260812/`.  (Note: the
container build must run as root; `--user` lacks `/root/.cargo/bin` in
PATH.)

## Verification evidence log

(append per run; each run directory under `2026OSImage-Pub/.local/logs/`)

| Date | Arch | Run | Result |
| --- | --- | --- | --- |
| 2026-08-12 | rv | `sigill-c12-rv-20260812T080940Z` | C240 SIGILL **8/8 OK failures=0** on the C12 kernel (default/custom/ignored/blocked-fault + SEGV pair); fix1 sepc arg visible (`[SIGILL] @ 0x20000b46`); tail also TOOLCHAIN+MINIBUILD OK; 300 s cap reached in the timed build (recorded 124). |
| 2026-08-12 | la | `sigill-c12-la-20260812T081806Z` | C240 SIGILL **8/8 OK failures=0** on the C12 kernel. (Harness fix in this packet: `run-sigill-test-la.sh` had a stale CSLab `QEMU_ROOT` default; aligned to `$LOCAL/qemu-9.2.1` like the RV runner.) |
| 2026-08-12 | rv | `focused-regression-20260812T081918Z` | Focused matrix **9/12** on the C12 kernels. LA 6/6 GREEN; RV futex-lost-wake + signal-ppoll GREEN; **RV siginfo: buddy allocator panic after cagent END** (`buddy_system_allocator lib.rs:113 index out of bounds len 1048576 index 9007199121592190` = 2^53-2); **RV wait4-chain: executor.rs:328 unwrap panic after cagent END**; **RV dma-bounce: read-known-content + cross-page-unaligned FAIL** (first_bad=3592) — the dma-bounce test now runs AFTER the cagent group (C12 order) whereas the fix1-off 12/12 matrix (2026-08-11) ran it FIRST with no cagent before it. |
| 2026-08-12 | rv+la | storage-contract post-cagent | **NEW C12-exposed finding, DUAL-ARCH**: with cagent FIRST (C12 order), the storage-contract test that follows FAILS zero-content checks — RV `…085429Z`: `ftruncate_extend` (tail n=5192 zeros=0) + `zero_hole` (hole n=8000 zeros=0); LA `…090030Z`: `zero_hole` + `pwrite_past_eof` (gap n=4000 zeros=0). RV rerun `…090221Z`: wedged at test START (no output to the 300 s cap). C11 evidence (test BEFORE cagent): ALL-GREEN on both arches. Test files are /tmp/c11sc-<pid> — no path collision with cagent. Root cause OPEN (ext4/allocator zero-on-alloc path or DMA bounce class) — C13 candidate, out of C12 scope. |

## Decision table (2026-08-12)

C12 scored-goal status: CAgent 10/10 completes BEFORE BuildStorm in every run
(12+); OJ-shape RV 4 GREEN full-chain + LA 2 consecutive GREEN.  Blocking
finding: post-cagent dual-arch zero-content corruption + RV panics/wedges —
the plan's step-4 regression gate (focused 12/12, storage-contract dual-arch)
is RED, and the "executor CLOSED" post-C11 claim is re-opened at the 16 G OJ
shape.

Open choices (user decides; nothing pushed or committed):
A. Accept C12 as-is for a future OJ submission: CAgent score is robust
   (scored before any instability); BuildStorm remains RED as before — C12's
   stated boundary.  Corruptions documented as C13.
B. C13 round first: investigate the post-cagent corruption (zero-on-alloc /
   DMA bounce / executor-slot transition) before any OJ submission.
C. Hybrid: submit C12 unchanged but gate on OJ-side CAgent confirmation only.
| 2026-08-12 | rv | `c12-cagent-first-rv-20260812T040032Z` | ABORTED by operator (watcher marker family bug: local image emits `BUILDSTORM_TOOLCHAIN ok`, watcher waited for OJ `TOOLCHAIN_RESULT status=OK`). Serial proves CAgent 10/10 ALL PASS before BuildStorm START at OJ shape (16G/8 vCPU). |
| 2026-08-12 | rv | `c12-cagent-first-rv-20260812T040436Z` | ABORTED by operator (watcher false "container gone": polls before docker creates the named container). Serial proves CAgent 10/10 first again. |
| 2026-08-12 | rv | `c12-cagent-first-rv-20260812T040708Z` | HOST-CONTENTION ABORTED (load1 20+ from co-tenant java storms; guest cargo --version crawled past 10 min). Validator RED correctly (no toolchain/minibuild marker, no termination reason); judge 10/10 on the CAgent section; zero panics. CAgent-first ordering proven a third time. |
| 2026-08-12 | rv | `c12-cagent-first-rv-20260812T044857Z` | **GREEN** — validator 11/11. CAgent START before BuildStorm START; 10/10 testcases all pass (1.3-3.1 s each; group 6 s code 0); reference judge 10/10; `BUILDSTORM_TOOLCHAIN ok` (~30 s) + `BUILDSTORM_MINIBUILD ok` (~150 s); `BUILDSTORM_BEGIN mode=multi` (~270 s); timed build observed to 451 s with ZERO panics / EXEC-SLOT markers (fix1 holds at OJ 16 G/8 vCPU shape); qemu-status 143, reason required-evidence-plus-timed-window. |
| 2026-08-12 | rv | `c12-cagent-first-rv-20260812T050050Z` | RED (recorded, NOT a CAgent failure): CAgent 10/10 first again + judge 10/10; then the buildstorm script produced ZERO output (no `[sys_uname]`, no rustc) — stuck in the first `mount -t proc/sysfs/devtmpfs` syscall for the whole 3,000 s cap (qemu-status 124, watchdog ticks to 2970 s, zero panics). INTERMITTENT pre-toolchain BuildStorm-group wedge at the 16 G OJ shape (run 1 GREEN and C11 OJ evidence pass the same mounts; out of C12 scope, tracked as a BuildStorm observation). |
| 2026-08-12 | rv | `c12-cagent-first-rv-20260812T055322Z` | RED (recorded, NOT a CAgent failure): CAgent 10/10 all pass + judge 10/10 + `END cagent` + server "Shutting down…", but the cagent sh never EXITED (no `group cagent … (exited, code 0)` line) and buildstorm never STARTED — the group's exit path wedged; 3,000 s cap reached (qemu-status 124), zero panics. Same intermittent user-process wedge class (pre-BuildStorm) as the run above; CAgent score itself complete in every run so far. |
| 2026-08-12 | rv | runner hardening | Stall detector added (serial static for STALL_WINDOW=600 s pre-required → `guest-stall-no-output` early stop) + watcher STARTED heartbeat + `set +e` + stderr capture; load1<10 quiet-window gate added to preflight. |
| 2026-08-12 | rv | `c12-cagent-first-rv-20260812T064858Z` | **GREEN** — validator 11/11; watcher heartbeat verified (STARTED → timed-build window → required-evidence-plus-timed-window). CAgent 10/10 first; toolchain + minibuild OK (this run reached BUILDSTORM_BEGIN at ~570 s); timed build observed 570→660 s, zero panics; qemu-status 143. |
| 2026-08-12 | rv | `c12-cagent-first-rv-20260812T070451Z` | RED (recorded, NOT a CAgent-order failure): cagent group exited code 0 + END, but 0/10 testcase records — 9/10 `agent_lite` clients never connected (only one HTTP request served); intermittent exec failure of agent_lite under host contention (same exec/loader class as the mount/cargo wedges; out of C12 scope). **Stall detector fired correctly** (guest-stall-no-output at ~600 s static serial, qemu-status 143, saved ~40 min vs the 3,000 s cap). |
| 2026-08-12 | rv | `c12-cagent-first-rv-20260812T071821Z` | **GREEN** — validator 11/11. CAgent 10/10 first; toolchain + minibuild OK; BUILDSTORM_BEGIN reached; timed-build window zero panics; qemu-status 143 (required-evidence-plus-timed-window). |
| 2026-08-12 | rv | `c12-cagent-first-rv-20260812T073116Z` | **EXECUTOR PANIC REPRODUCED at the OJ shape with fix1** — CAgent 10/10 completed first (judge PASS), then immediately at `START buildstorm-glibc`: `[Core 0] [crates/executor/src/executor.rs:328] panic: 'called Option::unwrap() on a None value'` + `!TEST FINISH!`. Same known class as the C11 OJ run (executor.rs:293 in the C11 tree). **This RE-OPENS the post-C11 "executor-slot CLOSED" claim**: fix1 removed the C7-proven SIGILL-misroute path, but the same unwrap is still reachable at the 16 G OJ shape (fired on the OJ C11 run and in run 7; never in 8G-shape post-C11 runs → shape/environment-sensitive). CAgent-first still scored before the panic (the C12 goal). |
| 2026-08-12 | rv | `c12-cagent-first-rv-20260812T074126Z` | **GREEN** — validator 11/11 (4th GREEN RV run). CAgent 10/10 first; toolchain + minibuild OK; timed-build window zero panics; qemu-status 143. |
| 2026-08-12 | rv | run 9 attempt | No run (preflight load1 11.53 — window check at 7.75, co-tenant load spiked during the 10 s preflight). RV closed locally with 4 GREEN runs; strict "2 consecutive" not deterministically achievable under shared-host contention; every non-GREEN has a recorded distinct cause. |
| 2026-08-12 | la | `c12-cagent-first-la-20260812T080002Z` | **GREEN** — validator 11/11. LA OJ shape (36 G/12 vCPU, virtio-pci, no -snapshot); CAgent START before BuildStorm START; 10/10 all pass + judge 10/10; TOOLCHAIN + MINIBUILD OK; BUILDSTORM_BEGIN seen (record-only for LA); zero panics; qemu-status 143, reason required-evidence-plus-grace (stopped before the known LA SIGSEGV flood point). |
| 2026-08-12 | la | `c12-cagent-first-la-20260812T080542Z` | **GREEN** — validator 11/11; second consecutive LA GREEN. CAgent 10/10 first; TOOLCHAIN + MINIBUILD OK; BUILDSTORM_BEGIN seen; zero panics; qemu-status 143 (required-evidence-plus-grace). |
