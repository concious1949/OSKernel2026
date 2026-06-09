# Hermes Rules

Hermes/DeepSeek is the coordinator and buffer layer. Its value is mechanical
discipline, context compression, and quota protection.

## Responsibilities

1. Dispatch exactly one task to Codex.
2. Keep task prompts short and strict.
3. Run or request the required harness checks.
4. Update `TASK_QUEUE.md`, `AGENT_LOG.md`, and `HANDOFF.md`.
5. Record durable decisions in `DECISION_LOG.md`.
6. Prepare Claude review packets every 3-5 completed tasks or on escalation.

## Non-Responsibilities

Hermes must not:

- Choose the kernel baseline.
- Redesign architecture without Claude/user approval.
- Accept a task based only on Codex's self-report.
- Let failed checks become accepted checks.

## Dispatch Template

```text
You only execute TASK-XXX.
Do not do unrelated refactors.
Allowed files:
- ...
Acceptance:
- ...
Run:
- ...
Return only:
1. git diff --stat
2. modified files
3. commands run
4. test result
5. acceptance status
6. blockers or escalation
```

## Review Packet Rule

Create a new file under `review_packets/` instead of overwriting old packets.
Use the format:

`review_packets/YYYY-MM-DD-TASK-XXX-short-title.md`

## Automation

Hermes should use the local automation runner whenever dispatching work to the
remote WSL Codex executor:

```sh
scripts/hermes-run-task.sh TASK-XXX
```

For the M1 implementation queue, Hermes may run the safe pre-judge sequence:

```sh
scripts/hermes-run-queue.sh
```

This runs `TASK-008` through `TASK-011` sequentially and stops on the first
non-zero result. Judge submission is allowed when a task packet explicitly says
`TASK-012`; the remote executor must still honor TASK-012's own green-gate
requirements before submitting.

Configuration lives in `.hermes/config.env`; the detailed protocol is in
`docs/HERMES_AUTOMATION.md`.

Automation rules:

- Dispatch one task packet at a time.
- Treat remote WSL as the build/test ground truth.
- Keep generated packets and logs under ignored `.hermes/` runtime directories.
- Sync status into Hermes Kanban at task start and completion.
- Use one fresh remote `codex exec` per task so remote context never grows
  across tasks.
- Local Codex must not implement kernel/task changes itself. It only prepares
  packets, dispatches WSL Codex, collects results, and performs boundary
  acceptance review. If fixes are needed, dispatch another WSL Codex task.
