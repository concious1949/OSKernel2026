# LA-LTP wedge: the real fix (allocation-free timer-IRQ watchdog)

**Candidate:** `wip/la-watchdog-allocfree-20260625` @ `540242d` (off `ec85005` = the 1508 floor).
**Status:** validated on QEMU 9.2.1 (no wedge), basic-4 PASS both arches, BUILD_RC=0. **READY FOR HUMAN OJ-SUBMIT.**
**Diff vs 1508 floor:** two files only — `kernel/kernel/src/tasks/task.rs`, `kernel/kernel/src/watchdog.rs`.

## Root cause (recap)
The LoongArch-LTP collapse (glibc-la 152 / musl-la 0 on OJ) was ONE bug: a **re-entrant heap-spinlock deadlock**. The per-task wall-clock watchdog runs in the **timer IRQ** and allocated in two places:
1. `check_wall_deadline_from_timer` → `println!` (formatting allocates).
2. `check_user_task_deadlines_from_timer` → `swap_remove` dropping a dead `Weak<UserTask>` (deallocates).

Either can fire **while the interrupted task holds the global heap spinlock** (`runtime::heap`, a plain `spin::Mutex` `LockedHeap`). On a single core the IRQ spins forever on the held lock → total kernel wedge. Flaky + 9.2.1-only because the timer must fire inside the alloc window, which the slower TCG widens. The same re-entrancy also produced the sporadic lwext4 `LayoutError` (heap corruption). Proven by GDB backtrace (`#0 atomic_load (heap lock) … buddy_system_allocator::dealloc … Arc<UserTask> drop … watchdog.rs:86 … timer IRQ`).

## Why Fix A (the IRQ-safe global allocator) was the wrong shape
`wip/la-heap-irqsafe-20260625` wrapped the **global allocator** to disable interrupts around **every** alloc/dealloc. It fixed the wedge (LA-LTP 2592→4236: glibc-la 152→**1217**, musl-la 0→**877**) but the per-allocation `int_disable/int_enable` (CSR ops on every alloc, brutal under TCG) regressed the **timed** benchmarks and slowed the whole kernel:

| quadrant | 1508 floor | Fix A (OJ) | delta |
|---|---|---|---|
| glibc-la | 354 | 1399 | **+1045** (LA-LTP) |
| musl-la | 258 | 1098 | **+840** (LA-LTP) |
| glibc-rv | 1488 | 1433 | −55 (overhead) |
| musl-rv | 1652 | 1271 | −381 (overhead: lmbench/iozone tank + musl-rv LTP budget-truncates) |
| **total** | **1508** | **1427** | **−81** |

Fix A *traded* RV for LA → net loss. The wedge fix was real; the method was too heavy.

## Fix B (this candidate): kill the IRQ allocations, leave the allocator alone
Make the timer-IRQ path **allocation-free** with **zero hot-path cost** (allocator byte-identical to 1508):
- **task.rs** — drop the `println!` from `check_wall_deadline_from_timer`. `exit_code` is still set (alloc-free) so kills still work; only the diagnostic line is gone. The two remaining IRQ-path ops provably don't allocate: `SigSet.insert` is a bitmask; the futex queue is `Vec<usize>` (drain drops plain usizes).
- **watchdog.rs** — prune dead `Weak`s in `register_user_task` (non-IRQ context) via `retain(strong_count>0)`; the timer IRQ now only `upgrade`s + checks deadlines, **never drops a Weak**.

## Validation (QEMU 9.2.1, the version the OJ uses; from-source on the course server)
Full LA walk, no benchmark-skip, OJ-exact cmdline:
- **elapsed 6602s** = ran the entire kernel 6600s budget; ended on the kernel's own `global deadline reached … forcing shutdown` (a wedge can't reach that — the executor would be frozen).
- **zero log gaps >60s** anywhere — no silent hang at any point.
- **both phases executed:** `GROUP START ltp-glibc` → completed → `GROUP START ltp-musl`.
- **watchdog fired ~2907× cleanly** (each slow case killed `:124`, then advanced), **no panic, no LayoutError, no wedge**. Fix A survived ~11 watchdog fires before wedging; Fix B survived 2907.
- Remote *pass count* is meaningless here (from-source 9.2.1 under host load is CPU-starved → the per-case 20s wall-watchdog times out nearly everything). The remote is a wedge/no-wedge oracle, not a pass-count oracle.
- **RV 10.0.2 no-regression:** glibc-rv LTP **221** (= clean 220 baseline), no panic.

## Why Fix B should beat 1508 (domination, not hope)
Fix B's kernel == the 1508 floor **except the timer-IRQ path**. Therefore:
- **glibc-rv + musl-rv: identical to 1508** (allocator/benchmark bytes unchanged) — none of Fix A's RV regression.
- **glibc-la + musl-la: get the wedge-fix gain** (expected ≈ Fix A's 1217 / 877, since the wedge fix is equivalent and case execution is untouched).

So Fix B is **≥ 1508 in all four quadrants and strictly greater in two**. Under any monotonic scoring formula the total must exceed 1508. (Fix A failed only because it was *not* dominant — it pushed two quadrants down. Fix B pushes none down.)

## Recommendation
Human OJ-submit `wip/la-watchdog-allocfree-20260625` (`540242d`). Main stays `ec85005`. Expected: ≈1508's RV + the LA-LTP recovery → first real move above the 1508 floor.
