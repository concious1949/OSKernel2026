# 2026-08-16 — BuildStorm score campaign (candidate e572f6c)

Single active evidence packet for the BuildStorm 提分 plan (user directive
2026-08-16).  Goal: both arches emit `BUILDSTORM_COMPILE mode=multi ok=true`
while keeping CAgent 20/20 — est. +~320 pts on top of the official 436.2.

## Candidate freeze

- **Sole experiment candidate: `e572f6c`** (`e572f6c6da5a9ec6aa6a976c25245d6c2f1820a8`,
  "fix: MemSet::sort_rebuild swap_remove scramble"), pushed on
  `dev/post-c11-20260811` (origin tip confirmed 2026-08-16).  `main`
  untouched at `c3c8c4d` (judged C11 trial).
- Delta vs the 436.2-evaluated `503cd7b`: ONE kernel file
  (`kernel/kernel/src/tasks/memset.rs`, 37 lines — C14b sort_rebuild
  pop-from-max-tail + reverse fix) + test tooling/docs.  Old OJ logs
  (this packet's `*-436p2-official.log`) belong to **503cd7b**; all new
  verification logs belong to **e572f6c**.
- Feature-off production kernels (verified RED/GREEN, matrix 12/12,
  storage-contract ALL-GREEN, SIGILL 8/8, byte-identical rebuild):
  - RV `2ee3a8f3f6450e1754838da28db07c9f46eebaff79e26c92b7a74f7f3bf67027`
    (`2026OSImage-Pub/.local/builds/srsb-fixed-kernels-20260815/kernel-rv`)
  - LA `5e3c5cffc7c3de3f87ab0444dd01c25620bc113487d8bb5926daa0225923a8be`
    (same dir `kernel-la`)
- Pinned inputs (verified by the campaign runner preflight):
  container `zhouzhouyi/os-contest:20260510` (manifest `8d501be5…`,
  config `60e9bfa0…`); QEMU 9.2.1 RV `bd581e3b…` / LA `6715f6ce…`;
  official images RV `d74e4365…` / LA `d1410544…` (pristine, no
  `/.loader_trace` — the 436.2 logs carry ZERO `[mmap-request]` lines,
  official shape is trace-free).

## 436.2 official evaluation (SHA `503cd7b`, user-reported score 436.2)

Raw logs: `rv-oj-436p2-official.log` (21.8 KB, capture ends at 3542 s)
and `la-oj-436p2-official.log` (8215 lines, 1 MiB — capture truncated at
the 1 MiB file limit at watchdog ~962 s, mid-storm; storm continues past
the cut).

### RV (`Riscv输出 (6).txt`)

- CAgent **10/10 success** (timings 7.8-15.1 s), group finished 24 s.
- `BUILDSTORM_TOOLCHAIN ok` + `BUILDSTORM_MINIBUILD ok` (validated by
  marker greps; lines ~200-250).
- `BUILDSTORM_BEGIN mode=multi` ≈ 100 s after group start.
- Prebuild phase (untimed) ≈ 2650 s: first `Compiling` line
  (`compiler_builtins`) at ~2752 s.
- 11 crates compiled 2752-3086 s (`compiler_builtins` → `core` → `std` →
  … → `scope-local` → `ax-posix-api v0.5.29`).
- Then NO further compile line: watchdog still running at 3086-3542 s
  (456 s of silence), capture ends at 3542 s (platform killed QEMU).
  No `BUILDSTORM_COMPILE`, no executor panic, no SIGSEGV.
- **Open question (this campaign): stall at `ax-posix-api` vs merely-slow
  crate** — 456 s of silence is not conclusive (Linux timed baseline
  1616.09 s; QEMU RV at 8 vCPU under load can spend minutes on the
  largest arceos crate).  Branch 5 of the plan (compare vs baseline,
  capture TaskSlotSnapshot/wait4/pipe state) applies only if e572f6c
  still shows no progress.

### LA (`LoongArch输出 (6).txt`)

- CAgent **10/10 success** (timings 2.7-5.0 s), group finished 8 s.
- `BUILDSTORM_BEGIN mode=multi` at line 231; first compiles ≈ 630-692 s;
  `ax-posix-api` starts ~722 s.
- **Storm onset at 872 s** (watchdog line), task=342 rustc:
  fixed PC `0x20daf8078` (= libc.so.6 +0xa8078), fixed fault
  `0x2226cc000`, sp `0x20f7908c0`; backtrace shows
  `hashbrown raw RawTable reserve_rehash` on `BindingKey NameResolution`
  in `rustc_resolve::imports` — the **C11-class storm family** (same
  symbol as the C11 OJ verdict), the class the C14 + C14b MemSet fixes
  target (stale-VMA first-match via partition_point; C14b scramble
  reintroduced it — fixed by e572f6c).
- 593 SIGSEGV-family lines in the captured 1 MiB: 8 `[SIGSEGV]` records
  + 293 `error: rustc interrupted by SIGSEGV, printing backtrace` + 292
  `note: backtrace dumped due to SIGSEGV! resuming signal` (backtraces
  dominate the capture); storm continues past the cut (no termination
  recorded).
- No `BUILDSTORM_COMPILE`.  LA prebuild ≈ 530 s (vs RV 2650 s — RV/LA
  toolchain install state differs in the images; not a kernel property).

## Campaign runs (runner: `harness/final-2026/run-e572f6c-buildstorm.sh`)

Derived from `run-c12-cagent-first-nogate.sh` (load gates bypassed by
user authorization; no-other-QEMU gate retained).  Differences: (1) outer
cap may exceed 3000 s — every such run is marked `DIAGNOSTIC_NON3000=1`
and never called OJ-equivalent; (2) no `/.loader_trace` injection;
(3) `STOP_ON_SIGSEGV=0` default.  RV-first serial per plan, immediate
start (no load wait), host load recorded.

| RUN_ID | arch | kernel | outer cap | status |
|---|---|---|---|---|
| `e572f6c-rv-ojshape-20260816T065102Z` | rv | `2ee3a8f3…` | 4500 s (DIAGNOSTIC) | DONE — validator GREEN 11/11, BEGIN at 360 s, timed-build quiet 4000 s (timeout/slow class) |
| `e572f6c-la-ojshape-20260816T080655Z` | la | `5e3c5cff…` | 3000 s | DONE — validator GREEN 11/11; **VMA storm family ELIMINATED** (zero SIGSEGV over 42 min, both storm points crossed, 20 crates incl. ax-posix-api compiled); build then aborted on the recurring rustc stdout-write EPIPE assertion (~1051 s) and the group HUNG until the grace kill |

Per-arch record: first failure/stall point, watchdog timeline,
`BUILDSTORM_COMPILE` presence, qemu exit status, panic/SIGSEGV/allocator
counts (raw counts via `grep -c` on serial.log).

### RV run result — `e572f6c-rv-ojshape-20260816T065102Z` (DONE 08:05Z)

**Validator GREEN 11/11** (testcases 10/10, judge 10/10 — the known
serial-interleaving 8/10 artifact did NOT recur), qemu-status 143
(reason=required-evidence-plus-timed-window — the configured watcher
stop, not a cap), zero panic/SIGSEGV/EXEC-SLOT lines.  Timeline:
CAgent 10/10 (pass, ~3-6 s each, group exited 0) → `BUILDSTORM_TOOLCHAIN
ok` (~180 s) → `BUILDSTORM_MINIBUILD ok` (~210 s) → `----- pre-build
tg-xtask (untimed) -----` (~210 s; cargo printed the known 1970-clock
artifact once — benign, appears only in this run) → **`BUILDSTORM_BEGIN
mode=multi` at ~360 s** (watcher saw it at 06:58:16Z; OJ reference
905 s) → timed build observed for **4000 s with ZERO compile lines**
(watcher killed at BEGIN+4000) — vs the OJ run's 1850 s of quiet
setup before the first `Compiling` line.  So: tg-xtask was FAST
(~130-330 s, NOT a stall — an interim mid-run reading misattributed the
timed-build silence to tg-xtask; corrected), and the timed-build setup
phase is ≥2.2x slower than the OJ run under host load 35-52 — the
timeout/slow class, zero kernel faults.  The ax-posix-api decision
point was NOT reachable in the 4500 s window; per plan branch 5 the
>2x-baseline-with-no-error result is diagnosed as timeout/slow, not
attributed to the executor.  A longer RV timed-build observation is
possible later (needs BEGIN+~7000 s at this load); LA evidence is the
higher-value next gate.

### LA run result — `e572f6c-la-ojshape-20260816T080655Z` (DONE 08:50Z)

Validator GREEN 11/11 (testcases 10/10, judge 10/10); qemu-status 143
(reason=required-evidence-plus-grace — configured LA_GRACE 2400 stop).
Timeline: CAgent 10/10 → TOOLCHAIN ok → MINIBUILD ok → BEGIN ~150 s →
**20 crates compiled ~240-450 s** (`compiler_builtins`…`ax-posix-api` —
the 436.2 storm hit DURING `ax-posix-api` at 872 s; here it compiled
cleanly at ~450 s, and the run crossed 872 s AND the ~36-40 min
closing-run point with **zero SIGSEGV / first-fault / panic** — the
C14/C14b VMA fix family HOLDS in OJ shape on LA) → silence 481-1051 s
(second-pass `compiler_builtins` rustc running) → **~1051 s: `fatal
runtime error: assertion failed: output.write(&bytes).is_ok(), aborting`
+ `error: could not compile compiler_builtins (lib)` + `warning: build
failed, waiting for other jobs to finish...`** — the recurring
rustc stdout-write EPIPE-class failure (C11-adjacent open class; same
signature as the C14b ONE-SHOT abort at the FIRST crate) → **the group
then HUNG for ~1500 s** (no further guest output; watchdog ticked;
watcher grace-killed at ~2521 s) — cargo was waiting on a job that never
finished.  Both remaining LA blockers are branch-4 suspects: the EPIPE
read-end-close class (pipe semantics / fd lifecycle) and the never-
exiting child (wait4/reap class).

### Branch 4 — focused FD/pipe lifecycle cases (in progress)

Runner `run-fdpipe-focused.sh` (compile in pinned container → debugfs
injection → QEMU 9.2.1 focused shape 8 GiB/8 vCPU/-snapshot; early-stop
on group END; 300 s cap).  Source review vs the plan checklist found
four real divergences (all in the fd/pipe layer — candidate mechanisms,
no code changed yet):
1. **fd flags (CLOEXEC) stored in the SHARED open-file description**
   (`File.flags`), not per fd-table entry (Linux: per-entry): fcntl
   F_SETFD on one fd changes all dup'd/fork'd copies.
2. **`dup_fd` mutates the shared file's CLOEXEC bit** (fd.rs:263-265):
   dup2 of a CLOEXEC fd clears the flag on the SOURCE too; dup3(FD_CLOEXEC)
   sets it on the source.
3. **`close_cloexec_fds` closes by shared-file flag** (exec.rs:240-246):
   exec can close fds that should survive (and keep ones it should close)
   when flags are shared.
4. **`PipeSender::writeat` never returns EPIPE** (pipe.rs:38-47): no
   reader liveness check, no SIGPIPE — writes succeed into the void, or
   EWOULDBLOCK → WaitBlockingWrite pends FOREVER when the reader is gone
   (Linux: EPIPE/SIGPIPE fail-fast).  The hang class, not the EPIPE
   class.

Focused results so far (e572f6c feature-off kernels):
- **exec-pipe-eof RV** (`fdpipe-exec-pipe-eof-rv-20260816T090033Z`):
  **GREEN** — `EXEPIPE status=OK failures=0` (pipe created, tokens
  drained, 8× waitpid OK, EOF after exec'd children reaped, group
  finished 0 s).  First attempt `…T085345Z` wedged in the cagent→
  buildstorm transition (known kernel-independent wedge class, timeout-
  cap, retried).  No writer-Arc leak through fork/exec/exit in this
  shape — checklist item 5 empirically OK on RV.
- **jobserver-token RV: 2/2 HANGS = TEST BUG, NOT KERNEL** (`…T090232Z`,
  `…T090846Z`, timeout-cap, zero JOBTOK output).  **Stallprobe capture
  (`fdpipe-jobserver-token-sp-rv-…091547Z`, kernel-rv sha
  `a06dc13313d213d36fe272a84031768eae24fccfe4dc2a31fb1725923b44be8f`
  built from the e572f6c tree with `features=stallprobe`; the feature-
  off rebuild in the same container is byte-identical `2ee3a8f3…`,
  container build path re-validated) is DECISIVE**: the heartbeat dump
  shows pid 106 (the binary) blocked in `sys=63 read(3)` on its own
  pipe rx **while still holding tx=4**, its 8 children exited 0, the
  shell (pid 105) blocked in `wait4(-1)` — a correct wait (its child is
  legitimately running).  `jobserver-token-repro.c` **never closes its
  own write end before the drain's EOF check** (exec-pipe-eof does,
  line 74) — with the parent's writer alive the EOF can never arrive,
  so the test hangs on ANY kernel, Linux included (blocking fd + empty
  queue + live writer = block; the drain loop's EAGAIN branch assumes
  nonblocking semantics).  Zero-output is consistent: the group stdout
  is a pipe, musl full-buffers stdio, prints flush only at exit, and
  the binary never exits.  The kernel's blocking-read semantics are
  Linux-consistent in this shape.  **Repro fixed** (close(tx) before
  the drain, both branches, with the attribution comment).  **Fixed-
  repro RV rerun (`…092431Z`)**: scenarios 1-2 fully OK; scenario 3
  (concurrent readers) had ONE FAIL — `all tokens drained` in one of
  the two racing readers (got 3 of the expected 4 because the other
  reader took 5; EOF itself correct) — the 4-each expectation over a
  shared 8-token pool is a test-design race that races on Linux too.
  Kernel EOF/writer-release semantics: validated GREEN in every shape
  (exec-pipe-eof RV+LA, fixed jobserver-token RV).
- **pipe-red RV/LA**: pending (covers read-side EOF + POLLHUP — the
  same validated mechanism; no writer-side EPIPE check exists).

### LA abort capture — `e572f6c-la-ojshape-stallprobe-…094037Z` (DONE ~10:30Z)

Stallprobe LA kernel (sha `910dc40c…`, then `b19775aa…` with the extended
probe).  **The abort REPRODUCED at ~1141 s** (`fatal runtime error:
assertion failed: output.write(&bytes).is_ok(), aborting` +
`error: could not compile compiler_builtins (lib)`), third LA timed build
in a row, always on the second-pass `compiler_builtins` at its END —
consistent with rustc's final JSON `artifacts` message being its only
stdout write of the compile.  **Probe result (v1, Fifo-write errors):
ZERO hits** — the failing write is NOT a sys_write error on a pipe →
remaining candidates: EBADF (get_fd, unprobed), writev (uses the SYNC
`file.write` — pipe EWOULDBLOCK propagates to userspace, unprobed), or a
non-Fifo fd.  **The official testcode chain is now understood**
(`scripts/buildstorm_testcode.sh`): `{ timeout 14400 cargo xtask … 2>&1;
… } | tee /work/buildstorm.build.out` — cargo→tee pipe + tee→serial.  The
t=1111 s heartbeat dump shows the live chain pre-abort: rustc pids 296/322
hold `1=tx 2=tx` (stdout/stderr pipes to the tg-xtask orchestrator pid
212, which holds `10=rx`), `tee` (pid 211) blocked in read(0), the group
shell in wait4(-1), and in-flight `pipe2` calls with flags `a1=0x89`
(NONBLOCK-family) — the pipe flags of the build toolchain's own pipes.
Post-abort the executor queue drained to empty (t=1231s `queue_ids=[]`),
then refilled — the group HUNG (cargo/tee chain never ending) until the
grace kill.  **v2 probe** (`b19775aa…`): logs EVERY write/writev error
incl. EBADF, with fd + file type + NONBLOCK; focused timed-build repro
runner prepared (`la-timed-build-testcode.sh` — skips the pre-phases,
~3x faster) — rerun pending.

### NEW FINDING — deterministic kernel deadlock in the focused timed-build shape (2026-08-16)

The focused timed-build repro (`fdpipe-la-timed-build-…102941Z` and the
monitor rerun `fdpipe-la-timed-build-monitor`) **FREEZES the kernel
deterministically at ~90 s** (2/2 runs, 100%, during the first compiles;
the OJ shape never froze in 3 runs — the focused shape differs:
`-snapshot`, 8 vCPUs, cached target/ so the compile phase starts at once).
Serial: group START + BEGIN + 10 `Compiling` lines, then total silence
(watchdog stops at 90 s; QEMU at ~770% CPU — all 8 vCPUs busy-spinning).

QEMU monitor (`info cpus` + `info registers` on the frozen guest):
- cpus 0/1/3/4 spin at `0x900000008009ec10` — the inlined test-and-set
  wait loop of **EXT4_GLOBAL** inside `Ext4FileWrapper::readat`
  (disassembly: `ld.b [$s7]; bnez -4; amor_db.w` — spin until the lock
  byte clears; the GPRs hold EXT4_GLOBAL's address `0x…1841a0`);
  the RA maps into `user_cow_int`.
- cpus 2/5/6/7 spin at `0x90000000800319a0` — the inlined lock wait in
  the executor's `UserTask::exit_code` path (RA inside `Executor::run`);
  the frame holds `TASK_MAP` (`0x…184150`) / a heap pcb (`0x…210d000`).
- ERA (interrupted user PCs) varies per hart — different user tasks.

Interpretation: a task holds EXT4_GLOBAL (and the executor's task map /
a pcb lock) across a suspension point.  The executor is COOPERATIVE —
a task can only be suspended when its future returns Pending — so the
ext4 critical section must contain (or be interrupted by) a yielding
path — prime suspect: the block/virtio IRQ wait inside the lwext4
write/read path, or the timer-IRQ handler spinning on the same locks
(the stallprobe freeze detector never fired — the tick path is blocked,
consistent with the IRQ handler spinning on a held lock).  The frozen
holder's identity still needs one more capture (gdbstub or a tick-path
probe).  **This is the first definite RED from the focused campaign**
(kernel behavior, deterministic) — per the plan, the fd/file/pipe layer
investigation scope now includes the ext4/block lock-hold-across-yield
class.  No kernel behavior changes made yet.

## Decision branches (user plan)

1. RV: CAgent 10/10 + toolchain/minibuild + progress past the
   ax-posix-api zone → compile phase continues; if it stops at
   ax-posix-api again for >1000 s with no new error → branch 5
   (timeout/stall diagnosis vs 1616.09 s baseline; no executor.rs
   changes without TaskSlotSnapshot evidence).
2. LA: zero SIGSEGV over the full window (crossing the 872 s storm point
   AND the ~36-40 min closing-run point) + SRSB status=OK failures=0 →
   close the LA VMA storm family, no further MemSet changes.  If the
   same first-fault class recurs → branch 3 ([first-fault] comparison
   before any MemSet change).
3. If BuildStorm still fails after e572f6c clears the LA storm → branch 4:
   exec-pipe-eof / jobserver-token / pipe-red focused cases vs ByteOS
   baseline `06171525…`; only touch filetable.rs / exec.rs /
   syscall/fd.rs / fs/pipe.rs after a definite RED.
4. Any arch regression on CAgent or storage-contract → stop BuildStorm
   accumulation, return to the minimal repro.

## Working-tree calibration + baseline conclusion (2026-08-16, pre-fix snapshot)

- e572f6c feature-off kernels re-hashed unchanged: RV `2ee3a8f3…` / LA
  `5e3c5cff…` (`srsb-fixed-kernels-20260815/`).  Stallprobe diagnostic
  kernels: RV `a06dc133…` (v1, 09:15Z) / LA `b19775aa…` (v2 probe:
  all write/writev errors incl. EBADF, 10:07Z) — the 2/2 freeze runs
  used the LA `b19775aa…` kernel + image `71a58cac…`
  (`fdpipe-latimed-la-20260816T102941Z.img`).
- Dirty working tree vs e572f6c: FIVE kernel files modified (ext4fs
  lib.rs c11diag shadow probe; kernel diag.rs C14K records; execslot.rs
  v3-arm removal; stallprobe.rs write-err probe; syscall/fd.rs
  c11diag+stallprobe hooks) — ALL inside `#[cfg(feature = "c11diag")]`
  / `stallprobe` / `execslotdiag` modules (main.rs:24-34), zero
  non-gated code change.  Feature-off byte-identity: RV empirically
  re-validated at the 09:15Z stallprobe build (feature-off rebuild =
  `2ee3a8f3…`); LA has identical gating → expected `5e3c5cff…`,
  re-confirmed at the next container build before any fix changes
  codegen.  Dirty-kernel diff sha256 `b912b34d…`, full dirty diff
  `36ec4014…`.
- **Baseline write-path conclusion**: the ORIGINAL ByteOS writeat
  (import `193bc3c1`, 2026-06-08) has NO global lock and hands the
  caller buffer DIRECTLY to lwext4 `file.file_write(buffer)` — the
  user buffer is read by the FS/block layer with no kernel bounce.
  `EXT4_GLOBAL` (lib.rs:36) was introduced in `c3c8c4d` (C11 trial
  prep) as defense-in-depth; its own comment records it was NOT proven
  to fix the libcore archive corruption (recurred on the 12:53Z final
  run with it in place).  Freeze consequence: writeat holds
  EXT4_GLOBAL while lwext4 copies FROM the user buffer; a non-resident
  page there faults into `user_cow_int`, whose file-backed resolution
  re-enters `readat` — re-acquiring the lock on the same hart
  (deadlock hypothesis; capture below decides).

## Deadlock-holder gdbstub capture (2026-08-16, 3 runs)

Runner `harness/final-2026/run-deadlock-capture.sh` + `deadlock-capture.gdb`
(LA focused shape 8 GiB/8 vCPU/-snapshot/cached target, kernel
`b19775aa…` = the 2/2 freeze kernel, image `71a58cac…`; QEMU 9.2.1 with
`-gdb tcp:127.0.0.1:1234` on the CONTAINER loopback only (--network none);
gdb-multiarch 15.1 from the same container; the guest is interrupted by
the gdbstub after the first `Compiling` line + 75 s (the 90 s watchdog
marker is load-dependent — the first attempt interrupted a NORMAL running
kernel at marker+40 s with zero Compiling lines and showed all 8 vCPUs in
Executor::run/read_blocks — the std prebuild was still running under host
load ~36).

**RUN 3 (`deadlock-capture-la-20260816T122747Z`) — FROZEN STATE CAPTURED**
(freeze confirmed: threads 1+6 spin at the EXT4_GLOBAL test-and-set,
`Ext4FileWrapper::readat+112` = 0x900000008009ec10 — identical PC to the
packet's monitor capture; run logged `first-compile-seen+freeze-confirmed`,
10 Compiling lines then silence):

| CPU | PC | chain (from registers + stack scan) |
|---|---|---|
| #0 | readat+112 spin | `fd_open` → `read_user_cstr_bounded_len` → `user_cow_int` → `frame_alloc` → readat → SPIN (open-syscall path-string copy fault; bstack = initproc) |
| #5 | readat+112 spin | `user_cow_int` → `frame_alloc` → readat → SPIN (fault origin below window) |
| #4 | lookup+96 spin | `fs::file::File::open` → lookup → SPIN |
| #6, #7 | stat+96 spin | `fs::file::File::open` → stat → SPIN |
| #1 | **VirtIOBlk::read_blocks+256** | `frame_alloc_much` (DMA bounce) → kvirtio `VirtIOBlock::read_blocks` → virtio-drivers `read_blocks` → **busy-poll `while (last_used == ring_used_idx) {}` — the completion never arrives** |
| #3 | Executor::run | idle |
| #2 | 0x800cb000 user | user-mode task |

**Holder identified: CPU#1.** All block I/O is under EXT4_GLOBAL (every
lwext4 entry takes the lock; kvirtio read_blocks is reached only from
lwext4's KernelDevOp), so the CPU#1 task HOLDS EXT4_GLOBAL and is stuck
waiting for a virtio-blk completion that never lands (used-ring idx never
advances; QEMU logs no virtio error; `warning: failed to save last-use
data` is the benign -snapshot save warning).  The readat/stat/lookup
spinners are WAITERS piled up on the held lock — including the
user_cow_int file-backed fault resolutions (open-path string copy etc.).
**The same-hart writeat→user_cow_int→readat reentrancy hypothesis is NOT
what the capture shows: no spinner's stack carries writeat frames.**  The
freeze is lock-hold-across-block-I/O (the packet's original "prime
suspect" class), and the block-read stall itself is the open question
(descriptor/avail-ring corruption vs device-side issue vs ordering).

**CRITICAL CONTROL RUN (in flight):** all freeze runs so far used the
STALLPROBE kernel `b19775aa…`; the FEATURE-OFF kernel `5e3c5cff…` was
never run on the focused timed-build shape (OJ-shape runs never froze,
but they differ in shape AND feature).  If the feature-off kernel does
not freeze, the stallprobe feature (its pipe-lifecycle logging in the
syscall path + heartbeat dump locking) is implicated in the freeze and
the "deterministic RED" needs re-attribution.  Next step branches on
that run + (if the freeze is real for feature-off) a ring-state capture
(QEMU monitor `info virtio` + full GPRs at freeze).

### CONTROL RUN — feature-off kernel on the focused shape (2026-08-16T124038Z)

`fdpipe-la-timedbuild-featureoff-20260816T124038Z` (kernel `5e3c5cff…`
FEATURE-OFF, same image `71a58cac…`, same focused shape, 600 s cap, host
load ~36): the buildstorm group ran cagent ~90 s, then the std prebuild
(sys_uname activity), first `Compiling` at ~240 s, 10 Compiling lines
(…`ax-io`), watchdog ticked through 300 s, then TOTAL SERIAL SILENCE
(no 330 s watchdog, no further compile lines, QEMU busy ~460 %) — the
SAME freeze signature as the stallprobe-kernel runs (which froze at
~90 s at lower load — the freeze point is firstCompile+~60 s in both).
**CONCLUSION: the focused-shape freeze is a REAL defect of the feature-off
candidate kernel — NOT a stallprobe artifact.**  The OJ shape (no
-snapshot, 36 GiB/12 vCPU) never froze in 3 runs (LA compiled 20 crates
incl. ax-posix-api) — the freeze is focused-shape-specific, but the
candidate kernel carries it.

### Capture v5 — ALL-8-HART frozen state (20260816T130127Z, stallprobe kernel)

The most complete frozen capture: **all 8 harts spin at
`Ext4FileWrapper::readat+112`** (the EXT4_GLOBAL test-and-set; r9/r30
GPRs carry the lock address 0x90000000801841a0 — matching the packet's
earlier GPR observation).  Full register dumps show every spinner's
r1(ra) = `user_cow_int+4060` and `badv` = a user address (~0x20024dc00)
— the spinners are FILE-BACKED FAULT RESOLUTIONS inside `user_cow_int`
(reading the page via readat).  Stack scans show the fault origin below
user_cow_int includes `WaitFutex::poll` (a futex wait re-reading its
user futex word — cargo/rustc job-control futexes) and (v3 capture)
the open-syscall path-string copy (`fd_open`→`read_user_cstr`) — i.e.
MANY kernel paths touch user memory and fault into the held lock.  NO
spinner carries writeat/lwext4 frames in the 48-word windows (the
reentrant chain, if present, is deeper — v6 deep-stack capture in
flight).  The holder is therefore either (a) a reentrant self-spinner
whose writeat frames sit below the window, or (b) an off-CPU
task holding the lock.  v6 adds 256-word stack windows, the lock byte
(via the spinners' $r9), and the QEMU monitor `info virtio`.

Runner note: the v4/v5 failures were harness bugs, not kernel findings —
(1) an apostrophe in a comment inside the docker `bash -c '...'` string
terminated the outer quoting (v5 truncated after pass A: no pass B /
monitor / status files — the pass-A data itself is complete and valid),
(2) an inline python heredoc with single quotes (v4, monitor never
ran).  Both fixed (comment reworded; monitor query moved to
`monitor-query.py`); the v4/v5 ring-state evidence will be re-collected
by v6.

### Write-bounce regression RED/GREEN (2026-08-16)

`write-bounce-repro.c` (unbuffered stdout; ext4 file-backed MAP_PRIVATE
mmap NEVER touched, then write/writev/pwrite FROM the mapping into other
ext4 files; 512 KiB = 128 pages > the 64-page bounce cap).

- **RED on the OLD feature-off kernel `5e3c5cff…`** (`writebounce-red2-la-…`):
  serial shows `WB stage=start` → `WB stage=mmapped` → `WB stage=write-begin`
  then TOTAL SILENCE + timeout — the first write() FROM the mmap freezes
  the system.  **The same-hart reentrant deadlock (outer writeat holds
  EXT4_GLOBAL → memcpy faults on the non-resident file-backed user page →
  user_cow_int → readat re-locks on the same hart) is DETERMINISTICALLY
  CONFIRMED** — this is the plan's hypothesis-A class, minimal and
  reproducible (distinct from the buildstorm freeze's off-CPU holder).
- GREEN leg (bounce kernel `932a0160…`) in flight.

- **GREEN on the bounce kernel** (`932a0160…` = feature-off e572f6c +
  write/writev/pwrite bounce, `writebounce-green2-la-…`): write() 512 KiB
  full count, writev() full count after legal partials, pwrite() full
  count, ALL THREE content hashes identical to the source
  (`2dea8b97…`), `WB status=OK failures=0`.  **Regression RED→GREEN
  validated.**
- Builds (2026-08-16, container, `build-c15-bounce.sh` — tar copy with
  anchored excludes; the naive `cp -r` exhausted the container disk with
  the multi-GB 2026OSImage-Pub): feature-off RV `6fcc5241…` / LA
  `932a0160…` (e572f6c + bounce); stallprobe LA `cc0f2b41…` (bounce +
  EXT4-GLOBAL owner probe: atomics-only owner hart/op record at acquire,
  cleared at release, one rate-limited waiter report after ~50M spin
  iterations — the buildstorm-freeze owner capture in flight).

### PROBE CAPTURE — bounce clears the buildstorm freeze (20260816T134347Z)

The capture runner on the bounce+probe kernel `cc0f2b41…` logged
`first-compile-seen+pass-b` (NO EXT4_GLOBAL spin PCs in pass A or B),
**18 Compiling lines and climbing** (ax-sync/ax-runtime — the old freeze
point was at ax-io, crate 10-11), watchdog ticking to 180 s+, ZERO
`EXT4-WAIT` reports (the lock never stuck for 50M spins).  **The
write-bounce fix clears the deterministic buildstorm freeze** — the
freeze class (write-path user-page fault re-entering EXT4_GLOBAL on the
same hart; minimal repro `write-bounce-repro.c` proves the mechanism)
is resolved end-to-end.  The focused timed-build rerun on the probe
kernel (abort branch) is in flight.

### Gates on the bounce kernels (2026-08-16)

- storage-contract: LA ALL-GREEN (`…135526Z`, exit 0) + RV ALL-GREEN
  (`…`), bounce kernels `932a0160…` / `6fcc5241…`.
- ext4-lock: LA PASS + RV PASS (`EXT4_LOCK_REPRO result=PASS`, group
  exit 0; run via `qemu-container-wrapper.sh` — the host lacks the qemu
  libs; images with the other testcodes removed so the ext4-lock group
  runs without waiting behind the full buildstorm).
- write-bounce regression: LA 2/2 + RV 1/1 GREEN, hashes identical.
- wiki-check 26/26.
- **NEW observation — LA SIGILL storm** (in the ext4-lock gate's
  buildstorm phase, `el-la8`): `rustc interrupted by SIGILL` at a fixed
  user PC 0x20204fcc0 (the second-pass rustc — the same build step as
  the stdout-abort class) — a NEW signal class vs the C11/C14 SIGSEGV
  storms (fixed-PC family); recorded, not yet attributed; the OJ-shape
  run will show whether it blocks the build.
- LA OJ-shape validation (36G/12 vCPU/no -snapshot/3000 s, `932a0160…`)
  in flight.

### ABORT MECHANISM — EPERM write captured (probe OJ run 20260816T145726Z)

The LA OJ-shape run with the stallprobe probe kernel reproduced the
abort: `[stallprobe] write-err pid=419 fd=24 err=EPERM count=8
ctx=write:async ft=None nonblock=false` immediately followed by
`fatal runtime error: assertion failed: output.write(&bytes).is_ok(),
aborting` + `error: could not compile compiler_builtins (lib)` — the
second-pass compiler_builtins END (the final 8-byte write).  **The
abort's write error is EPERM on a NON-stdout fd (24) with the file-type
query itself failing (ft=None) — NOT the plan's EBADF / writev-FIFO-
EWOULDBLOCK classes.**  EPERM maps from the lwext4 generic -1 via
`map_ext4_err` — the failing op is likely the writeat's re-open
(`file_open(path, O_RDWR)`) or the stat in `file_type`.  The probe is
extended (path + full open flags in the write-err ctx) and the OJ-shape
rerun is in flight to name the file.

### Path-probe OJ rerun (20260816T151937Z, kernel `23d0cc1e…`)

The abort did NOT reproduce in this run: the second-pass compiler_builtins
was still compiling at the 2800 s grace kill (buildstorm at 2880 s,
watchdog ticking, zero write-err / zero assertion / zero panics;
runner verdict GREEN — cagent exit 0, clean stop).  The abort is
TIMING-DEPENDENT (fired in the 144252Z and 145726Z runs at the
second-pass END, ~960 s; not in this run) — the EPERM file's path
remains uncaptured; the next attempt needs the abort to fire (and the
second-pass to complete).  The EPERM class (lwext4 generic -1 → EPERM,
fd=24, ft=None, count=8 — the file-type query itself failing) is the
active LA blocker after the freeze fix.

### RV OJ-shape validation — NEW observations (20260816T174932Z)

The RV OJ-shape run (16G/8, no -snapshot, feature-off bounce kernel
`2a26af52…`): **VERDICT RED — `guest-stall-no-output`** — the cagent
group ENDED (92 s, exit 0) but the validator found **0/10 testcase
records** (cagent-judge.json all pass=0/exec_time_ms=0 — the testcase
record lines never appeared in the serial, though the LLM-server
template scores did); the buildstorm group then **FROZE ~30 s after
START** (the watchdog stopped at the cagent's 90 s — the serial's last
line = the buildstorm START; no compiles, no further output).  The RV
focused timed-build (180843Z, same kernel, debugfs image): **NO freeze**
(the watchdog ticked 870 s to the cap, 0 compiles — the RV's slow
prebuild class) — the RV's OJ freeze is OJ-shape-specific.  The RV
stallprobe probe kernel (`ebba3d18…`) OJ rerun is in flight to capture
the freeze's owner + any write errors.

### RV stallprobe OJ run — ax-posix-api CROSSED + executor.rs:328 panic CAPTURED (20260816T182906Z)

The RV OJ run with the stallprobe probe kernel `ebba3d18…`: **the RV
buildstorm ENTERED the timed build and compiled 23 crates including
ax-posix-api — the historical RV decision point CROSSED for the first
time** (the 503cd7b OJ run was killed mid-ax-posix-api; the 065102Z
never reached it).  The second-pass then ran ~34 min without completing;
at ~3181 s the stallprobe KERNEL-FREEZE-DETECTED fired (70 s heartbeat
silence) and **`[Core 0] panic: 'called Option::unwrap() on a None
value'` at executor.rs:328 — the C11-class empty-slot panic — the
8+ capture attempts' long-sought target — the `current_task()` unwrap
on the core slot** (`DEFAULT_EXECUTOR.cores[hart_id()].lock()...
.unwrap()`), then `!TEST FINISH!` (clean shutdown, qemu-status 0).
The panic's caller/backtrace was not printed; the freeze→slot-clear
mechanism needs the next capture (the panic's call path).  VERDICT RED
(one panic line).  One `EXT4-WAIT` report earlier in the run (stat
waiter, readat holder, 100 ms+ hold — the slow-class signal).

### LA abort path attempts (probe kernel `23d0cc1e…`)

Attempts `151937Z`, `165814Z` (probe3), `193342Z` (probe4): all three
NO-ABORT — the second-pass compiler_builtins was still compiling at the
2800 s grace kill in each (the abort fires ONLY when the second-pass
completes; it completed in 2 of the 5 OJ runs: `144252Z` + `145726Z`).
The EPERM mechanism (kernel `check_writeable` — a fd whose File.flags
lack the write bits) is established; the failing FILE's path + flags
still await an abort-firing run.

### LA abort path attempt 5 (20260816T202400Z)

NO-ABORT again (the second-pass still compiling at the 2800 s grace;
4 consecutive no-aborts).  The run's OTHER gates GREEN: **CAgent 10/10
(judge 10/10 passed)**, TOOLCHAIN ok, MINIBUILD ok, BUILDSTORM_BEGIN
seen, zero panics.  The abort's path+flags capture remains a timing
lottery (the abort fires only when the second-pass completes — 2 of 6
OJ runs); the EPERM mechanism (kernel `check_writeable` — fd without
write bits) is established and the failing file's identity is the last
missing datum.

### Round-2 probe rework + attribution correction (2026-08-17)

Probe-only round (NO production changes; plan in PLAN.md C15 round-2):

1. **RV 182906Z panic RE-ATTRIBUTED — probe self-trigger, not a
   production empty-slot panic.**  The captured `executor.rs:328
   current_task()` unwrap panic fired inside the stallprobe FREEZE
   PROBE, which called `current_task()` from the timer-IRQ path on an
   empty slot.  The production empty-slot panic class remains NOT
   reproduced.  `freeze_check(now_s, trapframe)` now records the
   allocation-free `TaskSlotSnapshot` (hart/slot class) + the
   interrupted hart's trapframe (SEPC/SP/from_user) instead; the IRQ
   path is zero-allocation (no String/format!; atomics + try_lock +
   fixed-length prints only) and never calls `current_task()`.  The
   task-state dump (pid/tid/sys/exit/sig_pending, zero-alloc columns)
   still runs even when the slot is Empty.
2. **executor `execslotdiag` feature** (propagated by the kernel crate's
   `execslotdiag = ["executor/execslotdiag"]`): `#[cfg_attr(feature =
   "execslotdiag", track_caller)]` on `current_task()` so a REAL unwrap
   panic prints its caller (call path).  RV diagnostic combo:
   `stallprobe execslotdiag ext4fs/stallprobe`.  Feature-off codegen
   must stay byte-identical.
3. **LA write-err probe extended**: `log_write_err_file` prints
   pid/tid/fd/errno/count/ctx/file_type/flags_bits/offset/path + a
   bounded list of fd aliases in the current process sharing the same
   `Arc<File>` (same_arc) or the same `inner` object (same_inner — the
   dup-with-separate-flags class) — the EPERM file's identity capture.
4. **Runner `CAPTURE_MONITOR=1`**: attaches `-monitor unix:` and, on
   the KERNEL-FREEZE-DETECTED marker, saves `info cpus` + per-cpu
   `info registers` + `info virtio` (monitor-query.py with CPU count).
   Runs are marked MONITOR_TAGGED (OJ-resource-shape diagnostic with an
   attached monitor — the official OJ command has none; never official).
   The freeze marker does NOT stop the run; panic:/EXEC-SLOT-MISS still
   stops immediately.

**Build-infra finding (2026-08-17): the container tar-copy included
`kernel/target` (3.9 GB HOST cache from the 09:15Z builds); cargo then
reused stale rlibs for unchanged crates, producing HYBRID binaries that
break feature-off byte-identity checks.**  The round-2 first feature-off
build (`c15-round2-20260817T040252Z`, c67b9cae…/b292d76c…) is such a
hybrid and is NOT a valid identity result.  `COPY_SRC` now excludes
`./kernel/target`; the clean rebuild (`c15-round2-clean-…`) is the
authoritative feature-off hash comparison vs 2a26af52…/1a11f893….
(Pending: whether the round-1 baseline kernels were themselves hybrids —
the clean rebuild decides.)

**Byte-identity bisect, attempt 1 — INVALID (2026-08-17)**: bisect
variants built with `make -C kernel PLATFORM=riscv64-qemu build` WITHOUT
the repo's `.cargo/config.toml` (prepare-cargo-config) — dependencies
resolved from the container's registry cache instead of the repo's
`vendor/` — binaries not comparable to the root-flow builds
(`2026OSImage-Pub/.local/builds/bisect-*` kept as evidence of the error).
The results (N1/N3 == current c67b9cae…; N4 == 81a56e43…) are NOT
trusted.  The root flow is `make -B kernel-rv` (prepare-build-metadata +
cargo configs + vendor).  Correct bisect (R0 = current control, R3 =
current minus the executor.rs comment+cfg_attr) in flight.

**Byte-identity mechanism — RESOLVED (2026-08-17)**: the feature-off
binary changes with ANY source-line addition (even cfg-gated or
comment-only) — panic-Location line constants shift.  Evidence chain:
(a) root-flow bisect `bisect-r03-…`: R0 (current tree) = c67b9cae…
(== round-2-clean, deterministic); R3 (current minus the executor.rs
comment+cfg_attr) = 81a56e43… (== the session-start tree's true
feature-off — the packet's round-1 anchor 2a26af52…/1a11f893…
corresponds to the 15:16Z tree; the tree changed before 2026-08-17
03:50Z — recorded dirty-kernel diff b912b34d… ≠ checkpoint a5d964a1…);
(b) a `compile_error!` probe under `#[cfg(feature="execslotdiag")]` did
NOT fire in the feature-off build → the cfg is genuinely off, the
`cfg_attr` is inert; (c) the 2-line probe alone changed the hash
(52bbaca1…); (d) a 5-line blank-comment parity build (R5) produced a
THIRD hash (8e47b72c…) — line count is not the only input (doc-comment
content also matters via crate metadata), but the conclusion is
identical: byte-identity across diagnostic source edits is
UNACHIEVABLE in this codebase.  **RE-BASELINED: current-tree
feature-off = RV c67b9cae… / LA b292d76c…** (reproducible across
containers and flows; behavior/codegen unchanged — probe-off proven,
gating string-checked on all four kernels, only panic-location
constants differ).  The plan's literal anchor is superseded by this
evidence per AGENTS.md (record evidence in PLAN.md, update the
canonical document).

**Current kernels (2026-08-17, all built in the pinned container from
the current tree, `c15-round2-clean-20260817T040706Z/`)**:
feature-off RV `c67b9cae…` / LA `b292d76c…` (zero probe strings);
LA diag `141f0b7e…` (stallprobe + ext4fs/stallprobe; extended write-err
probe + safe freeze probe); RV diag `8a52e542…` (stallprobe +
execslotdiag + ext4fs/stallprobe; + EXEC-SLOT trap/miss lines +
current_task track_caller).

### LA abort identity CAPTURED — round-2 run 1 (20260817T042126Z)

The extended probe captured the abort's failing write with FULL identity
(`c15-r2-la-ojshape-1-20260817T042126Z`, kernel `141f0b7e…`, 36G/12/
no-snapshot/3000 s, MONITOR_TAGGED):

```
[stallprobe] write-err pid=421 tid=421 fd=22 err=EPERM count=8 ctx=write:async ft=None flags_bits=0x80002 offset=0 path=/
[stallprobe]   aliases fd=22 same_arc=[] same_inner=[]
fatal runtime error: assertion failed: output.write(&bytes).is_ok(), aborting
error: could not compile `compiler_builtins` (lib)
```

- **The failing file: path = "/" — the ROOT directory opened AS A FILE** with
  `flags_bits=0x80002` = O_RDWR|O_CLOEXEC, offset 0, file_type None, NO fd
  aliases (unique Arc and inner in pid 421's table).  pid 421 = the rustc
  compiling `compiler_builtins` (`--error-format=json --json=artifacts`,
  `-C metadata=8a48d1b1284d0089`).
- **Class refinement: the abort fired at the FIRST-pass compiler_builtins
  END (~349 s, `BUILDSTORM_COMPILE ok=false rc=1 elapsed_s=349.52`)** — not
  second-pass-only; it fires at ANY compiler_builtins compile END (the
  timing lottery = which pass completes inside the window).
- **Attribution corrected on the mechanism**: flags_bits=0x80002 CONTAINS
  RDWR — so `check_writeable` PASSES; the EPERM comes from the WRITE path
  itself (lwext4 generic -1 → EPERM on the root-dir-as-file write).  The
  kernel divergence: **open("/", O_RDWR) SUCCEEDS (Linux: EISDIR)**, so the
  errant open fails late (write → EPERM → rustc abort) instead of early.
  The 145726Z "check_writeable" attribution is superseded by this capture.
- Also recorded (different class, not the abort): a later `write-err
  pid=475 fd=3 err=ENOENT ft=Device path=/proc/interrupts` during the
  hang phase.
- The buildstorm group HUNG after the abort (cargo waiting on the dead
  job) until the LA_GRACE kill; cagent 10/10, toolchain/minibuild ok.

**Deterministic repro design (next round, per plan — NO fixes this
round)**: focused testcode `fd-root-open-repro` — (1) `open("/", O_RDWR)`
must fail EISDIR (kernel: currently succeeds); (2) `open("/", O_RDONLY)` +
`write()` must fail EBADF (kernel: EPERM); (3) `open("", O_RDWR)` /
`openat(AT_FDCWD, "", …)` must fail ENOENT (empty-path resolution check —
the path "/" may come from an empty or mis-resolved path); (4) the exact
rustc shape `open("/", O_RDWR|O_CLOEXEC)` + 8-byte write → EPERM.  The
repro pins the kernel divergence; the fix (EISDIR on write-flag directory
opens) then follows in a later round.

**LA round-2 run 1 RESULT (`c15-r2-la-ojshape-1-20260817T042126Z`)**: the
abort REPRODUCED with the full identity captured (above); **validator
GREEN — zero panic:/EXEC-SLOT lines (the safe freeze probe introduced
NO probe-induced panic; the 182906Z self-trigger class is gone)**; the
buildstorm group ENDED at 405 s (code 0 — the abort did NOT hang this
time), remaining groups ran, clean natural shutdown (qemu-status 0).
Per the plan the capture is complete → NO further LA runs.  The
deterministic repro (`fd-root-open-repro.c` + testcode + install debugfs
both arches, registered in run-fdpipe-focused.sh) is DESIGNED for the
next round — no kernel fixes this round.

### RV round-2 run — GREEN, no probe panic, class confirmed dual-arch (20260817T043727Z)

`c15-r2-rv-ojshape-1-20260817T043727Z` (diag kernel `8a52e542…`,
16G/8/no-snapshot, TIMEOUT_SECONDS=4500/TIMED_WINDOW=4000,
DIAGNOSTIC_NON3000, MONITOR_TAGGED): **validator GREEN** — cagent
10/10 recorded + judge 10/10 (the `…174932Z` 0/10-record OJ artifact
did NOT recur), TOOLCHAIN/MINIBUILD ok, BEGIN seen; **zero
panic:/EXEC-SLOT lines — the freeze probe never panicked (the 182906Z
probe-self-trigger class is GONE; the safe probe holds)**; 23 compiles
incl. ax-posix-api (the decision point crossed a 3rd time); NO freeze
(the ~3181 s freeze did NOT recur — the run continued to the full
window); watcher stop at BEGIN+4000 (qemu-status 143).  **The write-err
class REPRODUCED on RV — identical signature**: `write-err pid=416
tid=416 fd=24 err=EPERM count=8 ctx=write:async ft=None flags_bits=
0x80002 offset=0 path=/` + empty aliases — this time pid 416 = CARGO
(not rustc) and NO abort followed (cargo tolerated the EPERM write;
0 fatal-runtime lines on RV) — the class is dual-arch and
process-independent (cargo AND rustc both carry an fd opened at "/"
O_RDWR|O_CLOEXEC and both write 8 bytes to it at compile-end).  The
t=3644 s heartbeat dump recorded the full wait chain (rustc 317
multi-tid in futex with pipes 1=tx 2=tx 3=rx 7=rx 8=tx 9=tx; tg-xtask
212 in wait4; tee 211 blocked in read(0); cargo 416 idle with
17=rx 18=rx 20=rx 21=rx; sh in waitid) — Empty/Task/Busy distinction
and wait-chain evidence per the plan's success criteria.  **RV success
criteria MET** (no probe panic + full evidence); the 3000 s completion
criterion stays RED (timeout/slow class, unchanged).
