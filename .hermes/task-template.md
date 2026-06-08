# Hermes Task Packet

Task:
Prepared by:
Date:

## Mission

You are the remote WSL Codex executor. Execute exactly the task described below.
Do not work on unrelated tasks.

## Required Reading

Read these files before editing:
- `docs/PLAYBOOK.md`
- `HANDOFF.md`
- `TASK_QUEUE.md`
- `HERMES_RULES.md`
- `REMOTE_EXECUTION.md`

## Guardrails

- Preserve user/Claude changes. Do not reset, checkout, or delete work you did
  not create.
- Keep edits scoped to the task acceptance criteria.
- Use the official image `zhouzhouyi/os-contest:20260510` for build/run truth.
- Do not submit to the judge unless this packet explicitly says TASK-012.
- Do not create placeholder `kernel-rv` or `kernel-la`.
- Record commands run and verification results.

## Task Section

Paste the exact `TASK_QUEUE.md` section here.

## Required Return

Return only:
1. `git diff --stat`
2. Modified files
3. Commands run
4. Test or harness result
5. Acceptance status
6. Blockers or escalation needs
