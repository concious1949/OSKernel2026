# TASK-030-A2 ACTIVATED (binding, 2026-06-12 ~23:30 CST)

The dormant card's trigger FIRED with real OJ evidence (judged 0fad45e,
total 712.2). The force-kill/wait silence defect is NOT an "ltp tail"
problem — the score sheet prices it at roughly 300-400 points:
- RV: libctest-musl stalled at pthread_cancel_points and the ENTIRE rest
  of the RV pipeline died — libcbench/iozone/lmbench/ltp all `-`/0 on rv
  while the SAME groups scored 42+42/21/13 points on la. (This matches
  the VERIFY run's RV red exactly.)
- BOTH arches: libctest froze at the pthread_cancel family, zeroing ~80
  later cases per arch that are known-passing (qsort, setjmp, string_*).
- LA: ltp-glibc printed only 17 cases then stalled (local v1 had reached
  102+753).
Risk-acceptance is REVOKED. Fixing this one defect is currently the
single highest-value task in the queue.

## Strategy ladder (try in THIS order; stop at the first that holds)

S1. MINIMAL VISIBLE DEATH (new — one order of magnitude smaller than the
five failed "complete cleanup" attempts): when a task is force-killed,
guarantee ONLY that its death is VISIBLE to its parent:
  (a) exit_code is set on the killed task, unconditionally;
  (b) the parent blocked in wait4 is woken (its wait future re-polled)
      and can reap that child;
  (c) nothing else — resource reclamation may be deferred or even leaked
      for now (log a one-line accounting note instead). Leaks are
      TASK-030 Phase B's job; visibility is the only thing the stalls
      need.
S2. KILL-CHILDREN-FIRST (from the dormant card): if the watchdog times
out a task that is itself BLOCKED IN wait4, SIGKILL its children instead
of it; the child deaths let wait4 return naturally and the parent exits
through the normal path.
S3. Full exit-path completeness — DO NOT ATTEMPT (five failures already).

## Regression gates (in order; all on fresh /tmp copies)

G1 (NEW, light, the OJ killer): libctest pair gate — RV image,
EXPECTED_GROUPS=libctest-musl, run run-static.sh through the
pthread_cancel/pthread_cancel_points window. PASS = the hang cases are
killed AND runtest continues to later cases (qsort/setjmp/string_* lines
appear) AND the group prints END. This exact stall reproduced in the
VERIFY run, so it is your fastest truth signal.
G2: cyclictest pair gate (la, EXPECTED_GROUPS=cyclictest-glibc,
cyclictest-musl) — musl must print END after the hackbench kill storm.
G3: LA full + RV full (survivability bar). BOTH green ALSO closes
TASK-023 as `completed` in the same commit (its verify failure was this
same defect).

## Budget and bookkeeping

- Iteration budget: 3 rounds total across S1/S2, judged on G1+G2 (cheap,
  minutes each). Same class failing twice in a row within a strategy =>
  move to the next strategy or stop. After the gates hold, ONE LA full +
  ONE RV full only.
- Hard wall: 6h. Rescue-commit before any forced stop.
- On green: update the closure packet + TASK-030 card (Phase A2 result)
  + flip TASK-023 to completed + HANDOFF (next: TASK-024 — note its
  scope grew: busybox file-write failures on la-glibc/la-musl/rv-musl
  with rv-glibc 53/55 clean, suspect QEMU 9.2.1-vs-10.0.2 or image-state
  or prior-group side effects; plus netperf GLIBC_PRIVATE and
  iozone-glibc silence) + OJ resubmission UNBLOCKED with a prompt-submit
  recommendation. Commit with trailers; local Mac pushes.
- On exhaustion: evidence packet with per-strategy findings, status
  blocked, stop. No S3. No scope escape.
