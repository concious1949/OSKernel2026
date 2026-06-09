#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ "$#" -gt 0 ]]; then
  TASKS=("$@")
else
  TASKS=(TASK-008 TASK-009 TASK-010 TASK-011 TASK-012)
fi

cd "${ROOT_DIR}"

task_status() {
  local task="$1"
  awk -v task="${task}" '
    $0 ~ "^### " task ":" { in_task = 1; next }
    in_task && /^### TASK-[0-9]+:/ { exit }
    in_task && /^Status:/ { print $2; exit }
  ' TASK_QUEUE.md
}

for task in "${TASKS[@]}"; do
  current_status="$(task_status "${task}")"
  if [[ "${current_status}" == "completed" ]]; then
    echo
    echo "=== Hermes queue skipping ${task}: already completed ==="
    continue
  fi
  if [[ "${current_status}" == "blocked" || "${current_status}" == "failed" ]]; then
    echo "=== Hermes queue stopped at ${task}: task status is ${current_status} ===" >&2
    exit 20
  fi

  echo
  echo "=== Hermes queue starting ${task} ==="

  set +e
  scripts/hermes-run-task.sh "${task}"
  status=$?
  set -e

  if [[ "${status}" != "0" ]]; then
    echo "=== Hermes queue stopped at ${task}: status=${status} ===" >&2
    exit "${status}"
  fi

  echo "=== Hermes queue completed ${task} ==="
done

echo
echo "Hermes queue completed all requested tasks."
