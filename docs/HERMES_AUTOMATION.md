# Hermes Automation

Purpose: let local Codex/Hermes prepare strict task packets, transfer them to the
WSL ground-truth workspace, run remote Codex non-interactively, and collect the
logs back.

## What Hermes Must Have Configured

- Passwordless SSH from macOS to WSL:
  `ssh -p 2222 lenovo@100.92.143.96`
- Remote Codex installed:
  `/usr/local/bin/codex`, currently `codex-cli 0.136.0`.
- Remote workspace synced or present:
  `/home/lenovo/oskernel2025-x`.
- Docker Engine in WSL with official image loaded:
  `zhouzhouyi/os-contest:20260510`.
- Local config file:
  `.hermes/config.env`.

No judge submission is automated yet. TASK-012 stays manual/user-confirmed.

## Normal Flow

Create a packet:

```sh
scripts/hermes-create-task.sh TASK-007
```

Dispatch it to remote Codex:

```sh
scripts/hermes-dispatch.sh .hermes/outbox/TASK-007-YYYYMMDD-HHMMSS.md
```

Collect logs later:

```sh
scripts/hermes-collect.sh
```

Runtime files land under `.hermes/outbox/`, `.hermes/inbox/`, and
`.hermes/runs/`; these are ignored by git.

## Adding Extra Instructions

If a task needs a narrow note, write it in a temporary markdown file and pass it
as the second argument:

```sh
scripts/hermes-create-task.sh TASK-007 /tmp/task-007-extra.md
```

The generated packet still includes the exact task section from `TASK_QUEUE.md`.

## Remote Codex Contract

`scripts/hermes-dispatch.sh` runs:

```text
codex exec --cd /home/lenovo/oskernel2025-x \
  --sandbox danger-full-access \
  --dangerously-bypass-approvals-and-sandbox -
```

The prompt is read from the transferred packet. This is intentional: WSL is the
external execution sandbox for build/test work, and the task packet keeps Codex
scoped to one task.

## Safety Rules

- Hermes dispatches one task at a time.
- Remote Codex must read `docs/PLAYBOOK.md`, `HANDOFF.md`, and `TASK_QUEUE.md`
  before edits.
- Do not reset or overwrite user/Claude changes.
- Do not accept a task from self-report alone; inspect logs and required files.
- Create review packets under `review_packets/` when acceptance is unclear or
  after 3-5 completed tasks.
