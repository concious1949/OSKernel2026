# glibc-LA lmbench `lat_proc fork` probe

**Date:** 2026-06-28
**Remote tree:** `/home/yxzhang/la-clone-burnerquar-20260628`
**Base:** `wip/la-clone-burnerquar-20260628` @ `31db380`
**Probe log:** `/home/yxzhang/la-clone-burnerquar-20260628/la-full-ts.zzlm-lmbench-glibc.log`

## Question

Pin whether the glibc-LA `lmbench` hang after `Pipe latency` is:

1. fork/clone blocking,
2. wait4/waitid not reaping zombies,
3. task/zombie accumulation exhausting task slots.

## Probe

Added temporary `ZZLM_*` instrumentation on the remote candidate worktree only:

- `sys_clone`: sampled non-thread fork entry/new-task/return with parent child counts and `TASK_MAP` size.
- `sys_wait4`: wait entry/block/return, child counts, zombie counts, task map size.
- `WaitPid`: ready/pending observations.
- process exit paths: parent child/zombie counts after exit signal.
- `waitid` dispatch: one-shot log if used.

Built with `make -B kernel-la`; `BUILD_ZZLM2_RC=0`.

## Result

`lmbench-glibc` reproduced the budget burn:

```text
1782639415 #### OS COMP TEST GROUP START lmbench-glibc ####
1782639457 Pipe latency: 251.1467 microseconds
1782639955 initproc watchdog: group lmbench-glibc exceeded 540s; killed remaining user tasks
1782639955 #### OS COMP TEST GROUP END lmbench-glibc ####
```

No `Process fork+exit` line was printed in the glibc phase. The following musl phase did print the expected fork results:

```text
1782639986 Pipe latency: 243.8708 microseconds
1782639992 Process fork+exit: 10173.5000 microseconds
1782639993 Process fork+execve: 10430.0000 microseconds
1782640006 Process fork+/bin/sh -c: 580381.0000 microseconds
```

Strict stats inside the `lmbench-glibc` window:

```text
window start=1782639415 pipe=1782639457 end=1782639955 dur=540 after_pipe=498
ZZLM_CLONE_IN: 258 logged, after_pipe=258
ZZLM_CLONE_RET: 258 logged, after_pipe=258
ZZLM_WAIT4_IN: 2162 logged, after_pipe=2160
ZZLM_WAIT4_RET: 2162 logged, after_pipe=2160
ZZLM_WAITID_UNIMPL: 0
unsupported syscall: 0
max_ch=1
max_zom=1
max_live=1
max_taskmap=6
lat_proc parent 6047:
  sampled clone seq range 6100..31800
  logged wait4 seq range 2144..27987
  wait4 IN/RET for parent 6047 both 2159
```

Representative live loop near the timeout:

```text
ZZLM_CLONE_IN  seq=31800 parent=6047 raw=0x1200011 ... ch=0 zom=0 live=0 taskmap=5
ZZLM_CLONE_RET seq=31800 parent=6047 child=31813 ... ch=1 zom=0 live=1 taskmap=6
ZZLM_WAIT4_IN  seq=27962 waiter=6047 pid=31869 ... ch=1 zom=1 live=0 taskmap=6
ZZLM_WAIT4_RET seq=27962 waiter=6047 child=31869 code=1 ch=0 zom=0 live=0 taskmap=5
```

## Conclusion

The original leading hypothesis is refuted:

- Not fork-side blocking: clone continues returning throughout the 540s window.
- Not wait-side non-reap: every logged `wait4` has a matching return, and `children` returns to 0.
- Not zombie/task-slot exhaustion: max child count is 1, max zombie count is 1, max `TASK_MAP` size is 6.
- glibc-LA does not use `waitid` here.

`lat_proc fork` is instead alive and spinning through normal fork/wait iterations until the group watchdog kills it. The child exit code `1` is expected: upstream `lat_proc.c::do_fork()` exits with `exit(1)` in the forked child, then the parent `waitpid`s it.

## Updated Root Direction

This is now a lmbench `benchmp` calibration/termination problem, not a kernel zombie leak. Upstream lmbench shape:

- `lat_proc fork` calls `benchmp(NULL, do_fork, cleanup, 0, parallel, warmup, repetitions, NULL)`.
- `do_fork()` loops `fork()` -> child `exit(1)` -> parent `waitpid()`.
- `benchmp_child()` loops forever around `(*benchmark)(benchmp_interval(...))`; it only stops when `benchmp_interval()` reaches cooldown and writes the done byte to the parent.

Next probe should target the `benchmp` stop condition:

- why `benchmp_interval()` never reaches cooldown for glibc-LA `lat_proc fork`,
- whether `gettimeofday` deltas after fork/wait are too small/negative/overhead-subtracted to 0,
- whether the parent/child control pipe or `select` readiness path misses the done signal,
- whether glibc-LA signal disposition around `SIGCHLD` perturbs benchmp's child state.

Practical probe ideas:

- Log `gettimeofday`/`clock_gettime` results for task 6047 only around the `lat_proc` window.
- Log `select`/`read`/`write` on the benchmp control-pipe fds for parent 6017/child 6047.
- If source-level instrumentation is possible in the image, force `ITERATIONS=1` or `ENOUGH=1` for lmbench-glibc as a diagnostic to see whether benchmp exits immediately.

## Update: benchmp stop-condition probe

**Remote log:** `/home/yxzhang/la-clone-burnerquar-20260628/la-full-ts.zzbm.log`
**Build:** `BUILD_ZZBM_RC=0`
**Run cleanup:** QEMU container `cbq-lafull` was killed after the `lmbench-glibc` watchdog fired; `RUN_ZZBM_RC=137` is expected from manual cleanup.

Added temporary `ZZBM_*` instrumentation:

- `execve`: detect `./lmbench_all lat_proc -P 1 fork`.
- `clone`: mark the benchmp child and the fork-work children.
- `pipe2`, `read`, `write`, `pselect`: trace benchmp control pipes.
- `gettimeofday`/`clock_gettime`: trace related tasks only.

The hang reproduced:

```text
1782643169 #### OS COMP TEST GROUP START lmbench-glibc ####
1782643227 Pipe latency: 239.3537 microseconds
1782643227 ZZBM_TARGET tid=6048 filename=./lmbench_all argc=5 args=["./lmbench_all", "lat_proc", "-P", "1", "fork"]
1782643709 initproc watchdog: group lmbench-glibc exceeded 540s; killed remaining user tasks
1782643709 #### OS COMP TEST GROUP END lmbench-glibc ####
```

Control-pipe reconstruction:

```text
ZZBM_PIPE tid=6048 rx=3 tx=4   # response
ZZBM_PIPE tid=6048 rx=5 tx=6   # start_signal
ZZBM_PIPE tid=6048 rx=7 tx=8   # result_signal
ZZBM_PIPE tid=6048 rx=9 tx=10  # exit_signal
ZZBM_BENCH_CHILD parent=6048 child=6049

ZZBM_WRITE tid=6049 fd=4 count=1 ret=Ok(1)  # child ready -> parent
ZZBM_READ  tid=6048 fd=3 count=1 ret=Ok(1)  # parent receives ready
ZZBM_WRITE tid=6048 fd=6 count=1 ret=Ok(1)  # parent sends start
ZZBM_READ  tid=6049 fd=5 count=1 ret=Ok(1)  # child receives start
```

After that, parent `6048` waits for the child `done` byte on response fd `3` and only times out:

```text
ZZBM_PSELECT_IN  seq=100 tid=6048 max=4 ... timeout=1.0
ZZBM_PSELECT_RET seq=100 tid=6048 reason=timeout num=0
ZZBM_PSELECT_IN  seq=200 tid=6048 max=4 ... timeout=1.0
ZZBM_PSELECT_RET seq=200 tid=6048 reason=timeout num=0
ZZBM_PSELECT_IN  seq=400 tid=6048 max=4 ... timeout=1.0
ZZBM_PSELECT_RET seq=400 tid=6048 reason=timeout num=0
```

The child `6049` never writes `done`, never enters result/exit control, and keeps running `do_fork()` batches:

```text
ZZBM_WORK_CLONE seq=1     parent=6049 child=6050  raw=0x1200011
ZZBM_WORK_CLONE seq=10000 parent=6049 child=16049 raw=0x1200011
ZZBM_WORK_CLONE seq=20000 parent=6049 child=26049 raw=0x1200011
ZZBM_WORK_CLONE seq=25500 parent=6049 child=31549 raw=0x1200011
```

`wait4` still reaps cleanly through the end:

```text
ZZLM_WAIT4_RET seq=27678 waiter=6049 child=31583 code=1 ch=0 zom=0 live=0 taskmap=5
```

The key new fingerprint is time-source asymmetry:

- Parent/top-level `6048` made 10,300+ `gettimeofday` syscalls during lmbench timing initialization before pipe setup.
- Benchmp child `6049` made **zero** `gettimeofday` or `clock_gettime` syscalls after fork, despite repeatedly executing benchmark batches for ~481s.

This matches upstream lmbench behavior where the outer `benchmp()` first calibrates `iterations`. The child only calls the benchmark with the current `iterations` returned from `benchmp_interval()`. Here the child receives `start` and then runs a huge single `do_fork(iterations)` batch without returning to `benchmp_interval()` to call `stop()`, write `done`, or enter cooldown.

## Updated conclusion

The hang is now pinned to `benchmp` calibration/iteration sizing, not process lifecycle:

- Control pipes are correct through ready/start.
- Parent is waiting for the expected `done` byte.
- Child is alive and making forward progress in fork/wait.
- Child never returns to the benchmp interval state machine.
- No zombie/task accumulation occurs.

Most likely root direction: glibc-LA time calibration after fork/inside the benchmp child is wrong or not visible as kernel syscalls, causing calibration to grow `iterations` to a huge value. A practical confirmation probe is to force `ITERATIONS=2` or a small `ENOUGH` only for `lmbench-glibc` `lat_proc -P 1 fork`; if it prints `Process fork+exit` and the group continues, this proves the remaining hang is the calibration batch size.

## Update 2026-06-29 — clock probe CLOSES the kernel-time-source door (a); lever C has no clean kernel fix

The prior conclusion left open door (a): "find what kernel-provided timing makes glibc-LA calibration scale iterations to ∞ — check whether the LA `gettimeofday` resolution/value differs for the glibc build vs musl." A direct runtime probe now **closes door (a)**.

**Probe.** Fresh clean worktree off `31db380` (`/home/yxzhang/la-clk-probe-20260629`), minimal *non-perturbing* instrumentation in `kernel/kernel/src/syscall/time.rs`:
- `sys_gettimeofday`: throttled one-liner every 2048 calls — cumulative `n`, `zero` (count of consecutive identical return values), guest `ns`, `tid`. ~5 lines per calibration burst ⇒ no Heisenbug.
- `sys_clock_gettime` clkid 2/3 (CPUTIME stubs): `warn!`→`error!` so any hit is forced to the serial log (the old "no kernel warnings" could have been a log-level artifact).
- Leak-proof LA walk (`--rm --name`, `timeout`, `-snapshot`, host-epoch-timestamped) → `la-clk-probe-20260629/clkprobe-walk.log`.

**Findings (lmbench-glibc group, lat_proc window):**
1. **CPUTIME clocks NEVER used** — `ZZCLK cgt-cpu` hits = **0** across the whole walk. glibc lmbench does not touch CLOCK_PROCESS/THREAD_CPUTIME_ID. The stub-returns-ZERO hypothesis is dead.
2. **`gettimeofday` is provably correct** — across 240k+ calls in lmbench-glibc, **`zero=0` always** (never a repeated value), guest `ns` advances monotonically at ~12.9µs/call. The early `lat_syscall` tests (`Simple fstat`, `Signal handler overhead`, `Pipe latency`) all calibrate with the *same* heavy `gettimeofday` traffic and **complete + print results fine** on glibc-la.
3. **The hang is `gettimeofday`-silent** — after the lat_proc parent (`tid 6052`) finishes its calibration burst (host `…795`), there are **162s+ of pure `initproc watchdog` ticks (60s→210s) with ZERO `gettimeofday`** before the group budget kill. This is the benchmp child grinding `fork+exit` with no time syscalls — identical to the ZZBM "child did 0 gettimeofday" fingerprint.

**Conclusion.** The kernel clock cannot differ between the glibc and musl builds — same `gettimeofday`/`current_time()` syscall, same source — and the probe shows it is fine, finely-resolved, monotonic, and unused-by-CPUTIME. ⇒ **Door (a) is CLOSED.** The runaway iteration count is **glibc-LA lmbench's own calibration logic**; the kernel then faithfully executes the huge `fork+exit` batch. lmbench ships in the OJ image (unpatchable). The only remaining kernel-side lever is door (b) — the resilient-harness per-case-budget / re-arm-cap — already deemed **risky/dead-end** (cannot distinguish a real harness blocked in `wait4` from a hung intermediate-with-children without risking killing the lmbench runner). **Net: lever C (+27 glibc-la lmbench) has no clean kernel-side fix within the risk budget. Recommend abandoning lever C.** Probe worktree + log retained on remote (`la-clk-probe-20260629/clkprobe-walk.log`; probe uncommitted, throwaway).
