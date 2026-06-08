#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STATUS_JSON="${ROOT_DIR}/.hermes/status/current.json"
DB="${HERMES_KANBAN_DB:-${HOME}/.hermes/kanban.db}"

if [[ ! -f "${STATUS_JSON}" ]]; then
  echo "status file not found: ${STATUS_JSON}" >&2
  exit 2
fi

if [[ ! -f "${DB}" ]]; then
  echo "Hermes kanban db not found: ${DB}" >&2
  exit 2
fi

PYTHON_BIN="${HERMES_PYTHON:-/usr/bin/python3}"
"${PYTHON_BIN}" "${ROOT_DIR}/scripts/hermes_kanban_sync.py" "$STATUS_JSON" "$DB" "$ROOT_DIR"
