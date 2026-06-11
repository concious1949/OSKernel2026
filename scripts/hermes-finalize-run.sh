#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUN_ID="${1:-}"
PYTHON_BIN="${HERMES_PYTHON:-/usr/bin/python3}"

if [[ -z "${RUN_ID}" ]]; then
  echo "usage: $0 RUN_ID" >&2
  exit 2
fi

cd "${ROOT_DIR}"
scripts/hermes-status-from-run.sh "${RUN_ID}" >/dev/null
"${PYTHON_BIN}" "${ROOT_DIR}/scripts/hermes_finalize_run.py" "${ROOT_DIR}" "${RUN_ID}"
scripts/hermes-kanban-sync.sh >/dev/null 2>&1 || true
