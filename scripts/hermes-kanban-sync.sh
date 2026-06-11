#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STATUS_JSON="${ROOT_DIR}/.hermes/status/current.json"
DB="${HERMES_KANBAN_DB:-${HOME}/.hermes/kanban.db}"

if [[ ! -f "${STATUS_JSON}" ]]; then
  echo "status file not found: ${STATUS_JSON}" >&2
  exit 2
fi

if [[ "${HERMES_KANBAN_REFRESH_STATUS:-1}" != "0" ]]; then
  RUN_ID="$(
    "${HERMES_PYTHON:-/usr/bin/python3}" - "${STATUS_JSON}" <<'PY'
import json
import sys
with open(sys.argv[1], "r", encoding="utf-8") as f:
    print(json.load(f).get("runId") or "")
PY
  )"
  if [[ -n "${RUN_ID}" ]]; then
    "${ROOT_DIR}/scripts/hermes-status-from-run.sh" "${RUN_ID}" >/dev/null 2>&1 || true
  fi
fi

if [[ ! -f "${DB}" ]]; then
  echo "Hermes kanban db not found: ${DB}" >&2
  exit 2
fi

PYTHON_BIN="${HERMES_PYTHON:-/usr/bin/python3}"
"${PYTHON_BIN}" "${ROOT_DIR}/scripts/hermes_kanban_sync.py" "$STATUS_JSON" "$DB" "$ROOT_DIR"
