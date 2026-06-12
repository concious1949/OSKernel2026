# TASK-030-A2-v2 (binding, 2026-06-13 ~00:10 CST) — stop killing, start delivering

Strategy pivot ruled by Claude after the E8 escalation. Three S1 rounds
plus the earlier five attempts all worked the "clean up after a forced
kill" frame. The new evidence (no watchdog line at all; S2 never got a
chance; re-enabling supervisor interrupts did not help) says the RV
stall is NOT "a hung case waiting to be killed" — the kernel itself
deadlocks/livelocks somewhere in the signal-delivery-to-blocked-thread
path that pthread_cancel exercises, taking the timer/watchdog down with
it. Therefore: STOP improving the kill path. Make cancel WORK so the
case completes normally and the kill path is never entered.

## Step 0 — unconditional, config-level, do this FIRST and commit it
Reorder groups: basic -> busybox -> lua -> libcbench -> iozone ->
lmbench -> iperf -> netperf -> libctest -> ltp (cyclictest stays
skipped). Rationale: on the judge, RV died inside libctest and lost
every later group (~100 pts of perf groups that LA banked). Moving the
scored perf groups BEFORE libctest shrinks the blast radius of any
remaining stall to libctest+ltp only. Zero risk: group order does not
affect scoring; total budget unchanged.

## Step 1 — diagnosis with a deadline (45 min, MANDATORY before any fix)
Minimal RV reproduction: run ONLY entry-static.exe pthread_cancel (the
4-case cancel family one at a time) on a pruned /tmp RV image copy.
Instrument with GATED trace (compile-time or env-gated, removed/gated
after) on the tgkill/SIGCANCEL delivery path: log entry/exit of (a)
target-thread lookup, (b) any lock acquisition, (c) pending-signal set,
(d) the wakeup of the target's blocked kernel future, (e) trap return.
Deliverable: the exact last trace line before silence = the deadlock
point. Also note whether timer interrupts still tick during the silence
(one timer heartbeat line every 5s, gated). If you cannot localize the
death point within the timebox, STOP and close with the trace evidence.

## Step 2 — the fix (2 iterations max, shaped by Step 1)
Implement correct thread-directed signal delivery so the cancel family
COMPLETES (pass or honest fail, never hang, never kernel death):
- tgkill marks the pending signal on the TARGET thread, wakes that
  thread's blocked kernel future (without holding the lock the future's
  poll path needs — fix lock scope/order if Step 1 fingered one), and
  the interrupted syscall returns EINTR/ERESTART so musl's SIGCANCEL
  handler runs in userspace and exits the thread.
- Forbidden: any further S1/S2 force-kill-cleanup work; scheduler-wide
  purges; touching unrelated paths. Keep the diff tight around the
  diagnosed point.

## Gates (in order)
G1': RV libctest window — all four cancel-family cases COMPLETE (any
honest result), runtest CONTINUES to qsort/setjmp/string_*, group prints
END, no 120s silence. Then same window on LA (must not regress).
G2: cyclictest pair gate on LA — no regression vs its known state.
G3: ONE LA full + ONE RV full (survivability bar). BOTH green also
closes TASK-023 as completed in the same commit (its verify red was this
exact RV stall) and sets HANDOFF to OJ-UNBLOCKED with a prompt-submit
recommendation.

## Budget / closure
- Step 1 timebox 45 min; Step 2 max 2 iterations judged on G1'; hard
  wall 5h total. Same-class double failure => evidence and stop (at that
  point the RV trap layer is formally a NEW error class with a precise
  death-point trace — escalate per E8 and Claude takes it with real
  coordinates).
- On green: closure packet update + TASK-030 card (A2-v2 result) +
  TASK-023 completed + push (local Mac retries through 502s).
- Never: OJ submission, TASK-024 work, editing judge scripts, touching
  staged masters.
