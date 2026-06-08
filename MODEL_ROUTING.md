# Model Routing

This replaces a manual token ledger. Agents should not guess exact quota. Use
static routing and early handoff instead.

## Claude / Claude Code

Use for:
- Project goal and macro architecture.
- Baseline selection.
- Acceptance criteria design.
- High-risk technical decisions.
- Phase reviews every 3-5 completed tasks.
- Any task that changes the allowed architecture or baseline.

Avoid:
- Routine code edits.
- Reading every Codex diff.
- Repeating mechanical test triage unless escalated.

## Hermes / DeepSeek

Use for:
- Dispatching one task at a time from `TASK_QUEUE.md`.
- Compressing context.
- Running or requesting harness checks.
- Updating `AGENT_LOG.md`, `HANDOFF.md`, and task status.
- Preparing review packets for Claude.

Hermes should not make architecture decisions. It should convert uncertainty
into a review packet.

## Codex

Use for:
- Concrete edits.
- Running commands.
- Adding tests and harness checks.
- Reporting fixed-format results.

Codex should escalate instead of debating macro strategy.

## Quota Policy

- Before Claude quota runs low, ask Claude to update or review `HANDOFF.md`.
- When Codex quota runs low, stop new tasks and summarize current diff/status.
- When both are tight, run local/remote mechanical checks and update logs only.

