# Autonomy Doctrine — how Codex keeps moving WITHOUT waking Claude

Standing decision 2026-06-13 (Opus): the pipeline must NEVER idle waiting
for Claude. "Wake Claude" is not an automatable action — Claude only runs
when the user opens the chat — so any hard dependency on Claude = the
human's time wasted + tokens burned idling. This doctrine removes that
dependency for all but three irreducible cases.

## THE DEFAULT: park-and-advance (use this ~95% of the time)
When the active task closes BLOCKED, or hits an error with no clean fix
inside its budget:
1. Commit + push whatever partial progress exists (rescue-commit).
2. Append the problem to `.hermes/PARKED-FOR-CLAUDE.md` (an append-only
   QUEUE, NOT a freeze) using the entry template at the bottom. This is
   async homework for Claude — it does NOT stop the pipeline.
3. Mark the task `parked` in TASK_QUEUE.md (a dormant card with its
   trace coordinates + reopen trigger).
4. ADVANCE: dispatch the next pending task in TASK_QUEUE.md that is
   INDEPENDENT of the parked defect. Almost everything is independent —
   024 glibc loader, 025 LTP infra, 026 libctest, 027 LTP sweep, 028
   network, 029 perf all stand alone.
5. Keep going. The queue flows. Claude picks up PARKED-FOR-CLAUDE.md
   asynchronously the next time the user brings Claude in, with zero
   pipeline downtime.

Independence test (is the next task safe to start while X is parked?):
YES unless the next card's own text says it depends on X, or X is a
build-breaking / panic-on-boot defect that would fail every run. A
contained stall/crash in one test group is NOT build-breaking — advance.

## THE ONLY THREE THINGS THAT FREEZE THE PIPELINE (rare)
Freeze = write `.hermes/FROZEN` (one line why) + the escalation entry +
notify user. While `.hermes/FROZEN` exists the duty session exits in ONE
line each cycle (cheap — NO probe, NO re-ack, NO token burn) until a
human removes it.
F1. OJ SCORE REGRESSION: a submission scored LOWER than the previous
    accepted total. Continuing could compound damage — freeze, escalate.
F2. NO INDEPENDENT WORK LEFT: every remaining pending task depends on the
    same parked defect (genuinely nothing safe to advance to). Then and
    only then is waiting unavoidable.
F3. DATA-LOSS / REPO-CORRUPTION RISK: dirty-tree about to be lost, git
    corruption, masters at risk. Freeze, preserve, escalate.

Everything else — blocked repairs, new error classes, "needs a new
strategy", reorder questions — is PARK-AND-ADVANCE, not freeze.

## ZERO-COST WAITING (the fix for last night's 10h token burn)
- The duty session FIRST checks `.hermes/FROZEN`: if present, exit
  immediately with one log line. No probe, no codex reasoning, no ack
  loop. (Last night's waste was re-acking an escalation every 15 min —
  banned: a frozen state is silent.)
- The old single-blocking-escalation file is replaced by the
  append-only `.hermes/PARKED-FOR-CLAUDE.md` queue, so multiple parked
  problems accumulate for Claude to batch-resolve, while the pipeline
  keeps advancing the whole time.

## WHEN THE USER NEXT OPENS CLAUDE
User says: "读 .hermes/PARKED-FOR-CLAUDE.md，逐个处理。" Claude reads the
queue, designs strategies/queue-reorders for each parked item, dispatches
fixes, and clears handled entries. The pipeline never waited for this.

## PARKED-FOR-CLAUDE.md entry template
```
## <date time> <TASK-id> <one-line title>  [status: PARKED|FROZEN-Fx]
- What blocked (1 line + exact error signature)
- Evidence: <log paths, commit hashes>
- Tried: <strategies + counts>
- Pipeline action taken: parked; advanced to <next TASK-id>  (or: FROZEN Fx)
- For Claude: <the specific decision/strategy needed>
```

## MAIN STAYS ALWAYS-SUBMITTABLE (added 2026-06-13 after main got polluted)
The judge builds main HEAD, so main must always be a clean, verified-good,
submittable kernel. Therefore:
- A rescue/WIP commit from a KILLED or BLOCKED run goes to a branch
  `wip/<TASK-id>` (push the branch), NOT to main. main only advances via
  (a) doc/workflow-only commits, or (b) a kernel commit that passed its
  task's verify gate.
- When a task is parked, its WIP lives on `wip/<TASK-id>`; resuming it
  means checking out that branch. main is left at the last verified-good
  commit.
- If main has ALREADY absorbed unverified kernel WIP (as happened with
  af1080b/TASK-024), do NOT submit until either a verify re-blesses main
  or main is reset to the last verified tag (`oj-712-floor` /
  `rvcancel-clean`). Resetting is only done when no run is building on
  main (never mid-run).
- Tags mark submittable points: after any judge-confirmed score, tag
  `oj-<score>`; after a local green verify, tag `verified-<date>`.

## INFRA-DEATH IS NOT A TASK BLOCK (added 2026-06-13 — the churn bug)
If a run died because the WSL VM restarted/was-killed (symptoms: very
short VM uptime, run process gone with no real code error, SSH was
flapping) — that is INFRASTRUCTURE death, NOT the task being blocked by
its own logic. Do NOT park-and-advance (that churns the queue into
half-done branches and nothing ever completes). Instead: rescue WIP to
its wip/<TASK> branch, and RE-RUN THE SAME TASK once the VM is stable
again. Only park-and-advance when a task is blocked by its OWN
code/logic on a STABLE VM. If the VM cannot stay up >1h, FREEZE the
pipeline (write .hermes/FROZEN) — dispatching on a dying VM is pure
waste — and escalate the stability problem, do not keep churning.
