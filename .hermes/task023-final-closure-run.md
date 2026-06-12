# TASK-023 FINAL CLOSURE RUN (binding, 2026-06-12 ~16:50 CST)

This run CLOSES TASK-023 by ROUTING AROUND the cyclictest-musl stall, not
by fixing it. The stall root cause (a force-killed task blocked in a
kernel wait future — task 6 in syscall 260/wait4 — never completes its
exit path, so initproc waits forever) is now TASK-030 scope. Three narrow
repair attempts (0e984f3, 8bba9d1, 5f09a30) did not clear the pair gate;
do NOT attempt a fourth.

## The only kernel change allowed (small, config-level)

1. Group order: move the `cyclictest` group to the VERY END of the group
   sequence (after ltp). Rationale: even if something in it ever stalls
   again, every scored group has already run and the timer-interrupt
   global deadline still guarantees shutdown.
2. Profile-A skip list: SKIP `cyclictest-musl` (no run, no markers — the
   contest does not score unrun test points). KEEP `cyclictest-glibc`
   enabled: the pair gates proved it prints START+END truthfully in 90s.
3. Nothing else. No watchdog/executor/purge changes. No stall root-cause
   work. If you believe another change is required, STOP and record why
   instead of making it.

## Verification (the part that has never happened in 20h: both arches)

4. LA full: official image, `--network none`, fresh /tmp copy of the
   read-only master `/home/lenovo/Downloads/oscomp-sdcard/sdcard-la.img`,
   full profile-A, `TIMEOUT_SECONDS=6600 STALL_TIMEOUT_SECONDS=120`.
   Survivability bar ONLY: every non-SKIP group prints START and END (or
   truthful watchdog kill + END), zero output stalls >120s, zero
   panic/page-error, clean poweroff, QEMU exits, basic 32/32 per libc,
   busybox/lua streams not regressed. Group-content failures (LTP 139s,
   GLIBC_PRIVATE, per-case fails) are NOT failures for this bar.
5. RV full: same shape with `sdcard-rv.img` via `./harness/run-rv.sh`.
   This is the FIRST RV full ever — RV-only issues may surface. You may
   make AT MOST ONE targeted RV-only fix and rerun RV ONCE. Do not touch
   shared/LA-affecting paths for it.
6. Hard wall: produce the closure outcome within 3 hours of run start
   even if a rerun must be skipped.

## Closure bookkeeping (mandatory)

7. On both-arch survivability green:
   - Update `review_packets/2026-06-12-TASK-023-closure.md`: append the
     LA/RV full results (per-group seconds tables), the cyclictest
     reorder+skip decision, and flip the verdict to
     `completed (partial: cyclictest-musl skipped; stall root cause
     routed to TASK-030)`.
   - Set TASK-023 `Status: completed` (with the partial note) in
     TASK_QUEUE.md; update HANDOFF.md (next dispatch: TASK-024; OJ
     resubmission UNBLOCKED) and AGENT_LOG.md.
   - Commit everything with task trailers; push if credentials allow,
     otherwise record the publication blocker (local Mac will push).
8. On failure: record the exact evidence (log path + last lines), make NO
   further fixes, set Status back to blocked, commit the evidence, stop.
9. Never: start TASK-024 work, submit OJ, create new broad LA repair
   rounds, or modify the staged master images.
