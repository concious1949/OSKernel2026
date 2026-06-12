# TASK-030-A2-v3 (binding, 2026-06-13 ~00:55 CST) — align LA to the proven RV fix

NOT a new gamble: A2-v2's Step 2 COMPLETED all four RV cancel cases —
the thread-directed-delivery direction is proven. What remains is
aligning LoongArch to the two semantics RV now implements. The traces
already give exact coordinates:
- LA `pthread_cancel_sem_wait`: signal handled, then `sigreturn restored
  ret=0x0 sepc=0x12003f2a8` and stalled — the interrupted futex wait was
  resumed as if nothing happened. The interrupted syscall must return
  -EINTR (or musl's expected error) after sigreturn, exactly as RV now
  does. Suspect: LA trap-frame return-value/sepc restore semantics in
  the sigreturn path.
- LA `pthread_exit_cancel`: `task 6 futex wait enter` then no cancel
  delivery observed — LA's futex wait lacks the pending-signal wakeup
  that RV's now has.

## Step 0 — RESCUE THE ASSET FIRST (mandatory, before anything else)
The worktree holds UNCOMMITTED mixed changes including the SUCCESSFUL RV
cancel fix (executor.rs, task.rs, syscall/mod.rs, syscall/task.rs,
initproc.rs, user/mod.rs, fs/). Immediately:
1. `git add -A && git commit -m "TASK-030 WIP: RV cancel delivery
   working + LA experiments"` (worktree-level rescue, kernel paths only
   — leave the judge/staged assets alone as always).
2. Then review and, if practical, follow with a cleaned commit
   separating the proven RV+shared semantics from dead LA experiments.
   The RV success must never again exist only in a dirty tree.

## Step 1 — LA alignment diagnosis (30 min timebox)
Compare, side by side, how RV vs LA implement: (a) waking a blocked
futex wait when a signal becomes pending; (b) restoring the trap frame
after sigreturn so the interrupted syscall returns -EINTR instead of
resuming silently. The likely seams: the loongarch64 paths in
polyhal-trap / signal frame build/restore, and the futex wait loop's
pending-signal check (shared code — verify it is actually compiled/hit
on LA via the existing gated trace).

## Step 2 — the alignment fix (max 2 iterations)
Implement the two LA-side semantics to match RV. Keep the diff tight to
the diagnosed seams. Forbidden: kill-path work, scheduler-wide changes,
RV-path edits beyond what sharing genuinely requires.

## Gates (in order)
G1'-LA: all four cancel-family cases COMPLETE on LA, runtest continues
to later cases, group prints END, no 120s silence.
G1'-RV regression: same window still green on RV (do not break the win).
G2: cyclictest pair gate on LA — no regression.
G3: ONE LA full + ONE RV full. BOTH green => in the same closing commit:
flip TASK-023 to completed, update the closure packet, set HANDOFF to
OJ-UNBLOCKED with prompt-submit recommendation, mark TASK-030 card
"A2 complete (cancel delivery both arches); Phase B memory pending".

## Budget / closure
Hard wall 4h. Step 2 same-class double failure => commit everything,
evidence with updated traces, status blocked, stop (the LA trap-layer
coordinates will then be exact enough for a surgical escalation).
Never: OJ submission, TASK-024 work, editing judge scripts, touching
staged masters.
