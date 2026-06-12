# TASK-030 dispatch focus (2026-06-12 ~20:40 CST)

Execute the TASK-030 card in TASK_QUEUE.md with its EXECUTION ORDER
RESCOPE: Phase A (force-kill completeness, item 3b) FIRST. Definition of
the defect, from two independent reproductions: a task force-killed
while blocked in a kernel wait future (both victims were in syscall 260
/ wait4: cyclictest-musl task 6, ltp-glibc task 18443) never completes
its exit path — exit_code never set, waiters never woken, children never
reparented — so the waiting shell/initproc goes silent until the harness
stall gate fires.

Fix requirements (Phase A): killing a blocked task must (a) wake/unblock
its kernel future immediately, (b) every kernel wait loop checks the
kill flag each iteration and returns early, (c) the exit path completes:
exit_code set, resources reclaimed, children reparented to initproc and
reapable, waiters notified.

Gates in order (all on fresh /tmp copies of the staged masters):
1. cyclictest pair gate -> cyclictest-musl must print END after the
   hackbench kill storm (was: silent).
2. ltp-glibc segment gate around the v2 stall window (bin order ~150-180
   incl. clock_settime*) -> no 120s silence.
3. ONE LA full + ONE RV full (survivability bar). Both green ALSO closes
   TASK-023: flip its card to `completed (partial: cyclictest skipped;
   settime follow-up -> TASK-029)` in the same closing commit, update
   HANDOFF (next: TASK-024; OJ resubmission UNBLOCKED).
Phase B (memory resilience items 1,2,3,4,5,6 of the card) only after A
is green; may be split to a follow-up run if the 6h hard wall nears.
Iteration budget: 3 rounds on Phase A gates; 2-strikes per error class;
evidence-and-stop on exhaustion. Never start TASK-024 here; never touch
the staged masters; user submits OJ.
