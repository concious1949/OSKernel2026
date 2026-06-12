# TASK-023 FINAL CLOSURE RUN v3 (binding, 2026-06-12 ~19:30 CST)

v2 verdict was correctly produced and the rules were followed. The v2
failure is a NEW error class (not the cyclictest force-kill class), so
one targeted repair round is authorized under the 2-strikes rule.

## Root-cause hypothesis (verify FIRST, do not code first)

`ltp-glibc` stalled at case `clock_settime03` — a case that REALLY SETS
the system clock. Failure chain: `task 18443 syscall 260 exceeded
wall-clock limit; killed with SIGKILL semantics` -> 120s console
silence. Hypothesis: kernel-internal timing (per-task wall-clock limits,
group watchdog budgets, deadline arithmetic) reads a time base that
`clock_settime` can move. Set time FORWARD => every running task
instantly "exceeds" its limit (mass mis-kills, matching the log); set
time BACKWARD => every armed deadline lands in the far future and NEVER
fires (matching the 120s silence — and on the judge this means burning
the full 7200s, so this is OJ-critical, not cosmetic).
Supporting evidence: v1's ltp-glibc exited early at 102 RUN lines and
never reached the `c` cases; v2 ran deeper (164) and hit it.

## Step 1 — Diagnosis gate (timeboxed 45 min)

On a fresh /tmp copy of the LA master (diagnostic copies may be pruned;
judge scripts are never edited in place for scoring runs), reproduce the
failure with a minimal run that executes the `clock_settime*` LTP cases
(e.g. prune `/glibc/ltp/testcases/bin` in the COPY to the clock_* family,
or invoke the binaries via a local driver script). Capture:
- whether kernel time visibly jumps (log timestamps before/after),
- whether the mis-kill storm and the post-kill silence reproduce,
- which kernel code paths feed per-task limits / group watchdog / stall
  and global deadlines (time.rs, watchdog.rs, timer paths) and whether
  any of them read a settime-movable clock.
If the hypothesis is NOT confirmed, STOP: record findings, close blocked
per §Closure. Do not invent a different repair.

## Step 2 — The one authorized repair (small, bounded)

Decouple kernel-internal timing from user time-setting. Two acceptable
shapes — pick ONE, total diff target <= ~100 lines:
- Option A (preferred stop-loss): the time-setting family
  (`clock_settime`, `settimeofday`, `stime`-like, `adjtimex`,
  `clock_adjtime`) STOPS mutating the kernel's internal time base.
  Minimal honest form: return EPERM (or EINVAL where the ABI demands)
  without touching the clock. The LTP settime cases may fail — that is
  honest and cheap; the system stays sane.
- Option B (only if it is genuinely a few lines in this codebase):
  realtime = monotonic + offset; settime adjusts ONLY the offset;
  every watchdog/limit/deadline/stall computation reads the monotonic
  source. (Full Option B otherwise belongs to TASK-029/030.)
Additionally REQUIRED whichever option: audit that per-task limits,
group budgets, and the global deadline read a monotonic source (timer
ticks), not a settable wall clock. Fix only what the audit flags.

## Step 3 — Regression gates, strictly in this order

1. settime gate: the Step-1 minimal reproduction now completes without
   mis-kill storms or post-kill silence.
2. cyclictest pair gate (force-kill regression,
   EXPECTED_GROUPS=cyclictest-glibc,cyclictest-musl on a fresh copy) —
   it must not get WORSE than its known state (glibc START+END; musl
   stall is a known TASK-030 item and stays skipped in profile-A).
3. LA full (same shape as v2). Outcome rules:
   - PASS -> proceed to RV.
   - Stall at the SAME case/class -> repair ineffective: STOP, close
     blocked with evidence.
   - Stall at a DIFFERENT case/class -> a third error class: STOP, close
     blocked with evidence; that is TASK-030-grade systemic work, not a
     v4 here.
4. RV full (first ever): one RV-only fix + one RV rerun allowed.

## Step 4 — Closure (mandatory either way)

- Hard wall: closure outcome within 4 hours of run start.
- On green: append v3 results + per-group seconds for BOTH arches to
  `review_packets/2026-06-12-TASK-023-closure.md`; verdict
  `completed (partial: cyclictest skipped -> TASK-030; post-LTP sibling
  damage -> TASK-025; settime semantics follow-up -> TASK-029)`. Set
  TASK-023 `Status: completed` (partial note) in TASK_QUEUE.md; update
  HANDOFF (next dispatch TASK-024; OJ resubmission UNBLOCKED) and
  AGENT_LOG. Commit with trailers; local Mac pushes.
- On any STOP: evidence (log path + last lines + diagnosis summary),
  status blocked, commit, halt. No extra rounds.
- Never: broad repair loops, judge submission, TASK-024 work, editing
  judge scripts on scoring images, touching the staged masters.
