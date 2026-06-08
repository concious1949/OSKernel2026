# Decision Log

Record durable project decisions here. Do not use this for routine task logs.

## Pending Decisions

### DECISION-001: Baseline and Language

Status: pending Claude/user decision

Question:
Should the project start from scratch or fork a known runnable baseline kernel?
If forked, which baseline and commit? Which language should be primary?

Why it matters:
The contest requires copied or borrowed code to be clearly attributed in source,
documents, slides, and the first submitted version. This decision affects task
queue shape, AI disclosure, and implementation feasibility before 2026-06-30.

### DECISION-002: Architecture Order

Status: provisional

Current assumption:
RISC-V first, LoongArch later.

Reason:
The contest requires both `kernel-rv` and eventually `kernel-la`, but building
one real boot/test loop first reduces surface area and avoids false progress.

Needs confirmation from:
Claude/user.

