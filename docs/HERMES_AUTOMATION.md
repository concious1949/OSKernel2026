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

Judge submission may be automated only through the explicit `TASK-012` packet.
The remote executor must first satisfy TASK-012's green gates; local Codex only
performs boundary review and dispatch.

## Normal Flow

Run one queued task end-to-end:

```sh
scripts/hermes-run-task.sh TASK-008
```

This creates the packet, transfers it to WSL, starts remote Codex in detached
mode, writes the first `.hermes/status/current.json`, and marks the run
`in_progress` in Hermes Kanban. The active task should then be monitored only
at task boundaries with `scripts/hermes-status-from-run.sh RUN_ID`, which
lightly refreshes the remote `pid` and `exit-status.txt` without tailing logs.
When the run has an exit status, collect/finalize it before dispatching the
next task.

The project dashboard refresher (`scripts/hermes-start-dashboard.sh`) updates
`.hermes/status/current.json` from the same remote heartbeat data. It does not
block on Kanban by default; run `scripts/hermes-kanban-sync.sh` explicitly or
let finalization sync Kanban at task boundaries.

There are two different dashboards:

- Hermes Agent Kanban, usually `http://127.0.0.1:9119`, is the generic card
  board. It is useful for broad task state, but it does not show live QEMU
  group progress.
- The project live dashboard is served by `scripts/hermes-start-dashboard.sh`.
  Open the printed `Hermes live progress URL`, or run
  `scripts/hermes-progress.sh --watch 30` and open
  `.hermes/dashboard/progress.html`. This page shows remote Codex/QEMU
  processes, newest full-run log, current group marker, panic counts, and the
  suggested next action.

Runtime files land under `.hermes/outbox/`, `.hermes/inbox/`, and
`.hermes/runs/`; these are ignored by git.

Run the safe M1 queue:

```sh
scripts/hermes-run-queue.sh
```

By default this runs `TASK-008`, `TASK-009`, `TASK-010`, `TASK-011`, and
`TASK-012` in
order, stopping on the first failure. Each task gets a fresh remote
`codex exec` session, so the WSL executor does not carry an ever-growing chat
context. Remote Codex reasoning effort is configured through
`HERMES_CODEX_REASONING_EFFORT`, currently `xhigh`.

## Adding Extra Instructions

If a task needs a narrow note, write it in a temporary markdown file and pass it
as the second argument:

```sh
scripts/hermes-run-task.sh TASK-008 /tmp/task-008-extra.md
```

The generated packet still includes the exact task section from `TASK_QUEUE.md`.

## Manual Subcommands

Use these only when debugging the automation runner:

```sh
scripts/hermes-create-task.sh TASK-008
scripts/hermes-dispatch.sh .hermes/outbox/TASK-008-YYYYMMDD-HHMMSS.md
scripts/hermes-collect.sh
scripts/hermes-refresh-run.sh TASK-008-YYYYMMDD-HHMMSS
scripts/hermes-status-from-run.sh TASK-008-YYYYMMDD-HHMMSS
scripts/hermes-kanban-sync.sh
scripts/hermes-start-dashboard.sh
```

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
