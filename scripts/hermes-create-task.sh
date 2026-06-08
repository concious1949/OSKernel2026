#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TASK_ID="${1:-}"

if [[ -z "${TASK_ID}" ]]; then
  echo "usage: $0 TASK-XXX [extra-instructions-file]" >&2
  exit 2
fi

EXTRA_FILE="${2:-}"
if [[ -n "${EXTRA_FILE}" && ! -f "${EXTRA_FILE}" ]]; then
  echo "extra instructions file not found: ${EXTRA_FILE}" >&2
  exit 2
fi

TASK_QUEUE="${ROOT_DIR}/TASK_QUEUE.md"
TEMPLATE="${ROOT_DIR}/.hermes/task-template.md"
OUTBOX="${ROOT_DIR}/.hermes/outbox"
STAMP="$(date +%Y%m%d-%H%M%S)"
PACKET="${OUTBOX}/${TASK_ID}-${STAMP}.md"

mkdir -p "${OUTBOX}"

TASK_SECTION="$(
  awk -v task="${TASK_ID}" '
    $0 ~ "^### " task ":" { printing = 1 }
    printing && $0 ~ "^### TASK-" && $0 !~ "^### " task ":" { exit }
    printing { print }
  ' "${TASK_QUEUE}"
)"

if [[ -z "${TASK_SECTION}" ]]; then
  echo "task section not found in TASK_QUEUE.md: ${TASK_ID}" >&2
  exit 3
fi

{
  sed \
    -e "s/^Task:.*/Task: ${TASK_ID}/" \
    -e "s/^Prepared by:.*/Prepared by: Hermes automation/" \
    -e "s/^Date:.*/Date: $(date '+%Y-%m-%d %H:%M:%S %Z')/" \
    "${TEMPLATE}"
  printf '\n'
  printf '## Exact Task From TASK_QUEUE.md\n\n'
  printf '%s\n' "${TASK_SECTION}"

  if [[ -n "${EXTRA_FILE}" ]]; then
    printf '\n'
    printf '## Extra Instructions\n\n'
    sed -n '1,260p' "${EXTRA_FILE}"
    printf '\n'
  fi
} > "${PACKET}"

echo "${PACKET}"
