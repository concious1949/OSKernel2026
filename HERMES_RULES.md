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

Hermes should use the local automation scripts whenever dispatching work to the
remote WSL Codex executor:

```sh
scripts/hermes-create-task.sh TASK-XXX
scripts/hermes-dispatch.sh .hermes/outbox/TASK-XXX-YYYYMMDD-HHMMSS.md
scripts/hermes-collect.sh
```

Configuration lives in `.hermes/config.env`; the detailed protocol is in
`docs/HERMES_AUTOMATION.md`.

Automation rules:

- Dispatch one task packet at a time.
- Treat remote WSL as the build/test ground truth.
- Keep generated packets and logs under ignored `.hermes/` runtime directories.
- Do not automate TASK-012 judge submission without explicit user confirmation.
