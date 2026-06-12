# Local Codex Sentinel Brief — own the watch, the relay, the playbook

Audience: local Mac Codex. Effective 2026-06-12 ~18:30 CST, by user
decision. You now OWN run-watching, boundary reviews, and task relay.
Claude (planning) is consulted only for: scope rulings, queue rewrites,
OJ result analysis. The user is interrupted only for: OJ submission
clicks, the escalation cases in §6, and hard-wall overruns.

Read order on cold start: .hermes/CHARTER.md -> this file -> .hermes/RUNBOOK.md -> HANDOFF.md -> TASK_QUEUE.md (live
cards) -> docs/PLAYBOOK.md.

## 1. Watch the ACTIVE run (now: TASK-030-A2-v2 — cancel signal delivery pivot)

Cadence: autopilot probes; you act on alerts per RUNBOOK.

Current-run facts: binding file `.hermes/task030-a2v2-cancel-signal.md`.
Phases: Step 0 group reorder commit (perf groups before libctest) ->
Step 1 mandatory 45-min death-point trace (gated) on the
tgkill/SIGCANCEL delivery path -> Step 2 thread-directed signal delivery
(max 2 iterations) -> G1' all four cancel cases COMPLETE + runtest
continues + END (RV then LA) -> G2 cyclictest pair no-regress -> G3
LA+RV fulls (green also closes TASK-023, sets OJ-UNBLOCKED). Hard wall
5h. VIOLATIONS to watch: skipping Step 1 and patching blind; any
S1/S2-style kill-path diff; a 3rd Step-2 iteration; full logs outside
G3. On exhaustion the death-point trace MUST be in the evidence — that
is the input Claude needs for the RV-trap-layer escalation.

Signal -> response table:
- Diagnosis gate confirms hypothesis, fix lands, gates progress in
  order: healthy, do nothing.
- Diagnosis gate REFUTES the hypothesis and the run closes blocked with
  findings: that is COMPLIANT — 5-line summary, escalate to user.
- LA full passes, RV log appears: healthy. RV PASS + card flips
  `completed (partial)`: run §2 boundary review, then relay TASK-024
  (§3). Tell the user OJ resubmission is UNBLOCKED and a submission is
  recommended.
- LA full stalls again (same case OR different case) and the run closes
  blocked per its rules: COMPLIANT — escalate with the 5-line summary;
  the next move (TASK-030-first reordering) is a scope decision.
- A second repair attempt, a v4 log series, or any broad-loop sign
  (multiple new full logs beyond the gate sequence): VIOLATION — touch
  the directive file, rescue-commit, finalize, escalate immediately.
- runExit=running but no new log output for >20 min: deep probe. If the
  remote codex is wedged: rescue-commit (below), then
  `scripts/hermes-finalize-run.sh <RUN_ID>`, escalate.
- Hard wall passes without closure: same rescue path, no exceptions.
- Rescue-commit recipe (preserves work, never lose a dirty worktree):
  `ssh -p 2222 lenovo@100.92.143.96 'cd /home/lenovo/oskernel2025-x &&
  git add -A && git commit -m "TASK-0XX WIP rescue"'` — WSL never pushes;
  local pulls and pushes.

## 2. Boundary review checklist (EVERY run end, ~5 min)

1. Read the run's codex.log tail + the review packet it names.
2. Check the card's Acceptance bullets one by one — pass/fail each.
3. Verify the WSL commit exists; fetch/pull it locally; push to GitLab
   (retry through 502s with backoff up to 1h — platform flakes).
4. LOCAL COMMITS ARE PATHSPEC-ONLY (`git commit --only <files>`); the
   stale-index bug bit us twice (deleted watchdog.rs once).
5. Update `.hermes/oj-scores.csv` + a `Post-OJ review` block if an OJ
   result arrived.
6. Only then dispatch the next task.

## 3. Relay order and dispatch

030(Phase A closes TASK-023; Phase B memory) -> 024 -> 025 -> 026 ->
027 -> 028 -> 029 -> 031 -> 032 -> 033 -> 034 (then 035+ LTP batches as
ROI allows; full cards in TASK_QUEUE.md; REORDERED 2026-06-12 — 030 was
promoted ahead of 024 after v3 unified both stalls into the force-kill
exit-path defect).

Dispatch: `scripts/hermes-run-task.sh TASK-0XX` (cards are
self-sufficient; add an extra-instructions file ONLY to override a card,
as was done for the 023 closures).

Per-run governance defaults (apply to every dispatch):
- Hard wall 4h per run unless the card says otherwise.
- Repair-loop budget: if 2 consecutive repair rounds fail on the SAME
  error class, stop and write a blocker report instead of round 3 (the
  TASK-023 lesson: 15 rounds before someone called it).
- After every accepted task: push, recommend an OJ submission to the
  user, record the score row.

## 4. Per-task playbooks (expected snags -> pre-authorized responses)

### TASK-024 glibc loader chain
- Expect: mixed-tree libs (GLIBC_PRIVATE), silent libcbench-glibc death,
  ltp-glibc 139 storms, busybox la-glibc 27/55.
- If evidence of which .so got loaded is missing -> add a GATED openat/
  exec trace, rerun ONE minimal repro (netserver), remove/gate noise.
- If a path-order fix regresses ANY musl group -> revert immediately;
  the correct shape is per-ELF-tree isolation (a /glibc binary never
  sees /musl paths), not global reordering.
- If la-glibc busybox still <45/55 after the chain works -> log per-cmd
  errno table, close with it routed; do NOT chase non-loader gaps here.
- If a long run hits the OOM panic (030 not done yet) -> record and
  close; acceptance may read "chain fixed; soak deferred to TASK-030".

### TASK-030 memory resilience + force-kill completeness
- Run the cyclictest pair gate after EVERY change (cheap, ~3 min, it is
  the regression test for the killed-task exit path).
- If alloc-failure context can't be distinguished in one global handler
  -> fallible-alloc wrappers on user-driven paths first; handler only as
  last resort.
- If leaks are many -> fix top-1 by watermark, re-soak, iterate max 3
  rounds, route the tail.
- If the force-kill fix surfaces new hangs -> that IS the task; bisect
  with the pair gate, no scope escape.

### TASK-025 LTP scoring infra + hostile-case hardening
- Candidates for empty `$(basename)` are ordered in the card; test
  /proc/self/exe FIRST with the one-line busybox repro before coding.
- Do BOTH /proc/self/exe and rootfs /bin links + default PATH (belt and
  braces — glibc and musl busybox configs may differ).
- devfs nodes (/dev/null, zero, urandom) must survive hostile
  unlink/recreate — LTP damaged them AND sibling files (the post-LTP
  cyclictest launch failure). If file-level damage on the sdcard proper
  cannot be cheaply prevented, do not fight it: ltp-is-last already
  contains the blast radius; just harden devfs/proc and document.
- /tmp: tmpfs with a size cap + between-group cleanup, or LTP will fill
  it.

### TASK-026 libctest full
- pthread_cancel needs tkill/tgkill + SIGCANCEL delivery; aim for the
  minimal closed loop (cancel signal delivered, join returns). If full
  cancel-cleanup semantics balloon -> per-task limits keep hangs cheap;
  record the delta, take the passing majority.
- Dynamic side failures that mirror static passes are loader/TLS issues;
  check group-local lib resolution before touching case logic.

### TASK-027 LTP sweep + batch #1
- Sweep math first (cases/sec x budget); if coverage <60% of 8.5k ->
  drop ltp per-task limit to 10s and re-measure before any syscall work.
- ANY new kernel panic found by a hostile case = P0, fix immediately
  (the no-panic invariant outranks the repair-loop budget).
- Cluster table is the deliverable even if pass counts disappoint.

### TASK-028 network
- First failing syscall per subtest is the unit of work; keep a
  setsockopt/poll gap table. UDP `-b 1000G` will flood: drop-path
  stability matters more than throughput.
- Daemonize (ENODEV) should already be fixed by 025's devfs work; if
  not, fix open("/dev/null") in the daemon chain here.

### TASK-029 perf groups
- Clock monotonicity first (negative pagefault latency!) — clamp
  regressions; all metrics must be positive/sane before any tuning.
- lat_sig prot needs user SIGSEGV handling; if it balloons, skip that
  line, take the rest, record.
- cyclictest stays SKIPped until TASK-030 lands; re-enable via pair gate
  + then profile, never directly.

### TASK-031..034
- 031/032: driven strictly by the freshest cluster table; +150 targets;
  coverage rebalance in 032.
- 033: rank by (deficit ratio x row count); fix measurement-validity
  before performance; stop at diminishing returns.
- 034: regression gate + docs/AI-disclosure/license audit + tag
  `best-score-NNNN` rollback point + endgame calendar (daily lock-in
  from 06-27, freeze 06-29, final submission well before 06-30 23:59).

## 5. Cross-cutting iron rules (hard-won this week)
- ltp is ALWAYS the last group; nothing is ever scheduled after it.
- Never weaken harness detectors; never fake output; never auto-submit
  OJ — the user clicks.
- Official image + --network none + pinned toolchain is the only ground
  truth.
- Staged sdcard masters in /home/lenovo/Downloads/oscomp-sdcard/ are
  READ-ONLY; copy to /tmp per run.
- Multi-GB images never enter git; local commits pathspec-only.

## 6. Escalation matrix (when to interrupt the user)
- Machine-solvable (retries, rescue commits, finalize, GitLab 502): just
  do it, log it in AGENT_LOG.md.
- A run closed `blocked` after following its rules; or two repair rounds
  failed on the same error class; or acceptance bars conflict with
  reality: 5-line summary -> user decision.
- OJ submission moments (after each accepted task; mandatory after
  TASK-023 closes): prepare the evidence line ("commit X pushed, expect
  groups Y to score") -> user clicks.
- Hard-wall overrun or any data-loss risk: rescue first, then notify
  immediately.
