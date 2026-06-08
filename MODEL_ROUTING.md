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

## GPT-5.5 Temporary Claude Substitute

When Claude/Claude Code weekly quota is exhausted, the user's local GPT-5.5 may
temporarily act in the Claude/Opus decision role.

Use GPT-5.5 for:

- Phase planning and review.
- Reading Claude review packets.
- Updating or approving `TASK_QUEUE.md` when the decision is not contest-rule
  ambiguous.
- Temporary macro judgment while Claude is unavailable.

Restrictions:

- Do not let GPT-5.5 silently override durable Claude decisions already recorded
  in `DECISION_LOG.md`.
- Any baseline, license, or contest-compliance decision made by GPT-5.5 should
  be marked as provisional unless the user explicitly confirms it.
- When Claude quota returns, summarize provisional GPT-5.5 decisions in a review
  packet and ask Claude whether to ratify or revise them.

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
- If Claude quota is exhausted, route Claude-level planning/review to local
  GPT-5.5 and label its decisions provisional when they affect baseline,
  licensing, architecture, or contest compliance.
- When Codex quota runs low, stop new tasks and summarize current diff/status.
- When both are tight, run local/remote mechanical checks and update logs only.
