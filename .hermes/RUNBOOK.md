# RUNBOOK — error taxonomy and pre-authorized responses (E1..E9)

Audience: the local Codex duty session (codex-native scheduler). NOTE
(2026-06-13): the launchd autopilot layer was RETIRED — macOS TCC blocks
launchd from the Desktop workspace. The Codex Automation duty session is
now the single automation layer; it probes AND acts AND relays per
.hermes/CODEX-DUTY-PROMPT.md. Every incident MUST be matched against this
taxonomy first. Only E8 (no match) escalates to Claude. Every action
taken gets one line in `.hermes/autopilot.log` (machine) or
AGENT_LOG.md (Codex).

Severity legend: [AUTO] = machine handles it, no tokens.
[CODEX] = duty session handles it within this guide.
[PARK] = doctrine default: rescue-commit, append to
`.hermes/PARKED-FOR-CLAUDE.md`, mark card `parked`, ADVANCE to the next
independent task (NO freeze). See `.hermes/AUTONOMY-DOCTRINE.md`.
[FREEZE] = ONLY F1 OJ-regression / F2 no-independent-work / F3
data-loss: write `.hermes/FROZEN` + escalate. Never freeze otherwise.

## E1. Remote run wedged — process alive but no log progress >20 min
[CODEX] Deep-probe once (qemu alive? codex.log mtime? full-log mtime?).
If genuinely wedged: rescue-commit the remote worktree
(`ssh ... 'cd /home/lenovo/oskernel2025-x && git add -A && git commit -m
"TASK-0XX WIP rescue"'`), `scripts/hermes-finalize-run.sh <RUN_ID>`,
then E4 logic decides next.
NEVER kill without the rescue commit. The rescue commit goes to a branch
`wip/<TASK-id>` (so main stays always-submittable — see the doctrine),
NOT to main. WSL never pushes; local pushes the wip branch.

## E2. GitLab 502 / "did not send all necessary objects" / push rejected
[AUTO] Retry with backoff (3,3,5,10,15,30 min, cap 1h). It is a platform
flake — never blocks local work, never blocks a running remote task.
Still failing after 1h: [CODEX] note it in HANDOFF, keep a local bundle
(`git bundle create .hermes/backup.bundle main`), continue working.

## E3. Directive violation by the remote run
Signs: iteration count beyond the binding file's budget, a forbidden
strategy in the diff (e.g. S3 mass-cleanup), full-run logs outside the
authorized gate sequence, edits to judge scripts/staged masters.
[CODEX] Immediately: rescue-commit -> finalize -> set card Status
blocked -> one-line violation note in the card -> E4 decides next. Do
NOT let it finish the forbidden work first.

## E4. Run closed `blocked` after following its rules (2-strikes etc.)
[CODEX] Verify evidence committed; pull+push. If the card names an
untried fallback strategy within budget -> redispatch the SAME task with
it. Otherwise [PARK]: this is the doctrine DEFAULT — append to
PARKED-FOR-CLAUDE.md, mark the card `parked`, and ADVANCE to the next
independent pending task. Do NOT freeze (that was the 10h-idle bug).

## E5. Hard wall passed without closure
[CODEX] Same as E1 rescue path, then E4. A run may never outlive its
wall by more than one duty-cycle (45 min).

## E6. Local worktree pollution (stale index, Mutagen artifacts)
[AUTO-rule] All local commits are PATHSPEC-ONLY, always.
[CODEX] Never `git add -A` locally; never commit kernel files from the
Mac side; if the index shows staged deletions of files you did not
touch, restore from HEAD before committing anything.

## E7. Run closed GREEN (acceptance met)
[CODEX] Boundary review checklist (brief §2): acceptance bullets one by
one; WSL commit pulled + pushed; packet present.
Then: if the closing card or HANDOFF says "OJ resubmission UNBLOCKED" ->
write `.hermes/OJ-READY.md` (commit hash, expected score delta, one-line
rationale) and notify the user loudly — OJ submission is ALWAYS human.
Then mark the card completed if the run did not, and let autopilot relay
the next pending task.

## E8. NO MATCH / genuinely new error class
[PARK] — do NOT freeze. A new error class is async homework, not a
pipeline stop: rescue-commit, append to PARKED-FOR-CLAUDE.md with full
coordinates, mark the card `parked`, and ADVANCE to the next independent
task. Claude designs the strategy asynchronously next time the user opens
the chat. FREEZE only if this new error is itself F1/F2/F3.

## E10. Repair task closed BLOCKED but with a committed net-positive partial
Signs: a TASK-030-style repair run ends blocked, BUT (a) it committed a
real improvement (e.g. RV cancel fixed), and (b) the unsolved remainder
has a CONTAINED blast radius (a user-process crash that prints END, or a
stall on a group/case worth ~0 on the last OJ, bounded by ltp-last +
the global deadline), and (c) the NEXT pending queue task is INDEPENDENT
of the unsolved defect (e.g. 024 glibc loader vs an LA cancel stall).
[CODEX] Do NOT idle-escalate and wait for Claude. Instead:
1. Confirm the partial is committed and pushed.
2. Park the remainder as a dormant card (TASK-0XX-AN) in TASK_QUEUE.md
   with its trace coordinates and a reopen trigger.
3. Mark the repair task partial-complete; relay the next INDEPENDENT
   pending task automatically (normal green-path relay).
4. Write `.hermes/OJ-READY.md` if the partial is shippable, and notify
   the user.
This is the ONLY case where a "blocked" outcome still advances the queue.
If you are unsure whether the blast radius is truly contained, or whether
the next task is truly independent, fall back to E4/E8 (escalate). The
point of E10 is to stop 10-hour idle stalls when a safe forward path
exists — not to make risky scope calls. Claude pre-blesses a specific
E10 advance in the active run's binding file when applicable.

## E9. OJ result arrives (user pastes it / scores.csv updated)
[CODEX] Append the row to `.hermes/oj-scores.csv` and a Post-OJ review
block on the relevant card. If total DROPPED vs the previous submission:
freeze relay + [ESCALATE] (regression on the judge outranks everything).
If it rose: update the score map note in TASK_QUEUE and continue.

## Escalation file template (.hermes/ESCALATION-FOR-CLAUDE.md)
```
## <date time> <TASK-ID> <one-line title>
1. What happened (1 line, with the exact error signature)
2. Evidence: <log paths, last lines, commit hashes>
3. Taxonomy check: why E1-E7/E9 do not cover it
4. What was already tried (runs, strategies, counts)
5. Current safe state (what is frozen, what is preserved)
```
User wakes Claude with: "读 .hermes/ESCALATION-FOR-CLAUDE.md，出战略。"

## Standing iron rules (apply to every entry above)
- ltp is always the last group; nothing is scheduled after it.
- Staged sdcard masters are read-only; copy to /tmp per run.
- Never weaken harness detectors; never fake output.
- OJ submission is always a human click; automation only prepares
  OJ-READY.md.
- Repair-loop budget: 2 consecutive failures on the same error class
  ends the approach (E4), never a third try of the same thing.
