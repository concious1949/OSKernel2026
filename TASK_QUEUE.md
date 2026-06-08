# Task Queue

Status values: `pending`, `in_progress`, `blocked`, `completed`, `failed`.

## Active Queue

### TASK-001: Initialize Workflow Scaffold

Status: completed
Executor: Codex

Goal:
Create the project coordination files and harness scaffold without choosing a
kernel baseline.

Allowed files:
- `PROJECT_GOAL.md`
- `ACCEPTANCE_CRITERIA.md`
- `TASK_QUEUE.md`
- `AGENT_LOG.md`
- `DECISION_LOG.md`
- `HANDOFF.md`
- `MODEL_ROUTING.md`
- `CODEX_RULES.md`
- `HERMES_RULES.md`
- `REMOTE_EXECUTION.md`
- `review_packets/`
- `harness/`
- `scripts/`

Forbidden:
- Do not choose or fork a baseline kernel.
- Do not create fake `kernel-rv` or `kernel-la` outputs.
- Do not claim the kernel harness passes without a real kernel.
- Do not delete `contest_capture/`.

Acceptance:
- Workflow documents exist.
- Harness script fails clearly when `kernel-rv` is absent.
- Handoff records current state and waiting decisions.

Codex return must include:
- Files changed.
- Commands run.
- Harness result.
- Open decisions.

### TASK-002: Initialize Git and First Compliance Commit

Status: completed
Executor: Codex

Goal:
Initialize git, add ignore rules, and commit the workflow scaffold with a
meaningful message and AI usage trailers.

Allowed files:
- `.gitignore`
- All files from TASK-001

Acceptance:
- `git status` is clean after commit.
- Commit message includes task id and AI usage trailers.

Result:
- Local git is initialized.
- Remote URL uses explicit HTTPS username `T2026104229910571`.
- Existing remote `Initial commit` was merged with local history.
- `main` was pushed successfully to GitLab.

### TASK-003: Confirm Remote Docker Execution Path

Status: blocked
Executor: Hermes/Codex

Goal:
Verify that the official Docker image can be used on the remote machine reached
through `ssh -p 2222 lenovo@100.92.143.96`, with Mutagen syncing this workspace.

Allowed files:
- `REMOTE_EXECUTION.md`
- `HANDOFF.md`
- `AGENT_LOG.md`

Acceptance:
- Remote workspace path is known.
- `docker image inspect zhouzhouyi/os-contest:20260510` succeeds remotely, or
  the exact pull command/blocker is recorded.
- Remote architecture and Docker availability are recorded.

Current result:
- Remote SSH works.
- Remote is WSL2 x86_64.
- `git` and `make` are available.
- `docker`, `podman`, `mutagen`, and `qemu-system-riscv64` are not found in
  remote PATH.
- Official Docker image is not present remotely.

Blocked on:
- Installing/enabling Docker in WSL, or choosing a different remote execution
  path that can run `zhouzhouyi/os-contest:20260510`.

### TASK-004: Baseline Decision Packet

Status: blocked
Executor: Claude

Goal:
Choose from-scratch vs fork baseline, choose language, and confirm RISC-V-first
or dual-architecture strategy.

Acceptance:
- `DECISION_LOG.md` records baseline, language, attribution requirements, and
  first milestone.
- `TASK_QUEUE.md` is updated with implementation tasks based on the decision.

Blocked on:
- Claude macro strategy.
