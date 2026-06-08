# Hermes Automation State

Tracked files in this directory define the local-to-remote automation protocol.
Runtime packets, logs, and collected artifacts are ignored by git.

- `config.env`: remote WSL and Codex execution defaults.
- `task-template.md`: strict prompt skeleton for remote Codex.
- `outbox/`: generated local task packets, ignored.
- `inbox/`: copied packets, ignored.
- `runs/`: local and collected execution logs, ignored.

Use:

```sh
scripts/hermes-create-task.sh TASK-007
scripts/hermes-dispatch.sh .hermes/outbox/<packet>.md
scripts/hermes-collect.sh
```
