#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TASK_ID="${1:-}"
EXTRA_FILE="${2:-}"

if [[ -z "${TASK_ID}" ]]; then
  echo "usage: $0 TASK-XXX [extra-instructions-file]" >&2
  exit 2
fi

cd "${ROOT_DIR}"

if [[ -n "${EXTRA_FILE}" ]]; then
  PACKET="$(scripts/hermes-create-task.sh "${TASK_ID}" "${EXTRA_FILE}")"
else
  PACKET="$(scripts/hermes-create-task.sh "${TASK_ID}")"
fi

RUN_ID="$(basename "${PACKET}" .md)"
LOCAL_RUN_DIR="${ROOT_DIR}/.hermes/runs/${RUN_ID}"
mkdir -p "${LOCAL_RUN_DIR}"

echo "Hermes task packet: ${PACKET}"
echo "Hermes run id: ${RUN_ID}"

scripts/hermes-status-from-run.sh "${RUN_ID}" running >/dev/null
scripts/hermes-kanban-sync.sh >/dev/null || true
echo "Kanban: ${RUN_ID} marked in_progress"

set +e
scripts/hermes-dispatch.sh "${PACKET}"
STATUS=$?
set -e

scripts/hermes-collect.sh >/dev/null 2>&1 || true
scripts/hermes-status-from-run.sh "${RUN_ID}" >/dev/null
scripts/hermes-kanban-sync.sh >/dev/null || true
set +e
scripts/hermes-finalize-run.sh "${RUN_ID}"
FINALIZE_STATUS=$?
set -e

if [[ "${STATUS}" == "0" && "${FINALIZE_STATUS}" == "0" ]]; then
  echo "Hermes run completed: ${RUN_ID}"
else
  echo "Hermes run needs attention: ${RUN_ID} status=${STATUS} finalize=${FINALIZE_STATUS}" >&2
fi

echo "Local log: ${LOCAL_RUN_DIR}/codex.log"
echo "Remote log: /home/lenovo/oskernel2025-x/.hermes/runs/${RUN_ID}/codex.log"

if [[ "${STATUS}" == "0" && "${FINALIZE_STATUS}" != "0" ]]; then
  exit "${FINALIZE_STATUS}"
fi

exit "${STATUS}"
