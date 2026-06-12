# Strategic Charter — the standing strategy every agent executes against

Goal function: maximize judged OJ score by 2026-06-30 23:59, subject to
never regressing a previously-scored capability. Current trajectory:
408 -> 712.2; queue targets the 50k pool via LTP after the
force-kill defect (priced at 300-400 pts) falls.

Priority law (when choosing what to do next): expected points unlocked
x probability of success / wall-clock cost — recomputed from the latest
OJ score sheet, not from intuition. The queue order in TASK_QUEUE.md is
the current answer; only Claude reorders it.

Roles: remote WSL Codex executes cards. Autopilot (launchd, zero-token)
probes every 10 min and relays on green. Local Codex duty session
(launchd, 45 min) handles RUNBOOK E1..E9. Claude is woken (via
.hermes/ESCALATION-FOR-CLAUDE.md) ONLY for new error classes, queue
reorders, and OJ result analysis. The human clicks OJ submissions and
clears escalations; nothing else requires them.

Iron rules (no agent may override): official image + --network none +
pinned toolchain is ground truth; ltp is always the last group; staged
masters are read-only; never weaken harness detectors; never fake
output; never auto-submit OJ; pathspec-only local commits; rescue-commit
before any forced stop; 2-strikes per error class; every accepted task
ends with push + OJ-READY note.

Endgame calendar: from 06-27 at most one risky change/day behind the
full regression gate, submit daily; 06-29 feature freeze; final
submission with margin before 06-30 23:59 (details: TASK-034).
