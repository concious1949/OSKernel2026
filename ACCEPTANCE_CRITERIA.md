# Acceptance Criteria

This project treats machine-checkable results as the source of truth.

## Global Acceptance

A task is accepted only when all applicable conditions are true:

1. The task's own acceptance criteria in `TASK_QUEUE.md` are satisfied.
2. The required harness command passes, or the task is explicitly marked blocked.
3. Previously passing regression checks still pass.
4. The diff is limited to the files allowed by the task.
5. No existing tests or checks were deleted, bypassed, weakened, or reworded to
   hide failure.
6. AI usage and decisions are recorded in `AGENT_LOG.md` and, when relevant,
   `DECISION_LOG.md`.
7. The completed task is committed with a meaningful message and trailers.

## Contest Build Acceptance

The contest build path must eventually satisfy:

- `make all` runs inside the official contest environment or an equivalent
  pinned Dockerfile.
- The build emits `kernel-rv`.
- After RISC-V is stable, the build emits `kernel-la`.
- Generated outputs are ELF kernels, not placeholder files.

## Harness Acceptance

The local harness must eventually verify:

- The official QEMU command can boot the produced kernel.
- Test output contains required group markers:
  `#### OS COMP TEST GROUP START <name> ####`
  and
  `#### OS COMP TEST GROUP END <name> ####`.
- QEMU exits cleanly before timeout.
- Regression groups already marked green continue to pass.

The scaffold harness is allowed to fail until a real baseline/kernel exists.
False green placeholder kernels are not acceptable.

## Current Minimum Acceptance

Before M0 locks the exact baseline repository and commit, the workflow scaffold
is accepted if:

- Workflow documents exist.
- `review_packets/` exists.
- `harness/run-rv.sh` exists and fails clearly when no real `kernel-rv` exists.
- The remote execution strategy is documented.

## M0 Baseline Diligence Acceptance

M0 is accepted only when:

- Candidate testing happens inside `zhouzhouyi/os-contest:20260510`, or a
  documented equivalent ground-truth environment approved by the user.
- RISC-V and LoongArch build/boot/test evidence is recorded for each tested
  candidate.
- The chosen baseline repository and exact commit hash are recorded in
  `DECISION_LOG.md`.
- The license is recorded and confirmed contest-compliant.
- The first baseline attribution commit plan is written.
- The implementation task queue is updated from real pass/fail data, not memory
  or reputation.
