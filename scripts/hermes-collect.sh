#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="${ROOT_DIR}/.hermes/config.env"

if [[ -f "${CONFIG}" ]]; then
  # shellcheck disable=SC1090
  source "${CONFIG}"
fi

HERMES_REMOTE_HOST="${HERMES_REMOTE_HOST:-100.92.143.96}"
HERMES_REMOTE_PORT="${HERMES_REMOTE_PORT:-2222}"
HERMES_REMOTE_USER="${HERMES_REMOTE_USER:-lenovo}"
HERMES_REMOTE_WORKDIR="${HERMES_REMOTE_WORKDIR:-/home/lenovo/oskernel2025-x}"
REMOTE="${HERMES_REMOTE_USER}@${HERMES_REMOTE_HOST}"

LOCAL_RUNS="${ROOT_DIR}/.hermes/runs"
mkdir -p "${LOCAL_RUNS}"

scp -P "${HERMES_REMOTE_PORT}" -r \
  "${REMOTE}:${HERMES_REMOTE_WORKDIR}/.hermes/runs/." \
  "${LOCAL_RUNS}/"

echo "Collected remote Hermes logs into ${LOCAL_RUNS}"
