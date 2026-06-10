#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="${ROOT_DIR}/.hermes/config.env"
ENV_HERMES_REMOTE_HOST="${HERMES_REMOTE_HOST:-}"
ENV_HERMES_REMOTE_PORT="${HERMES_REMOTE_PORT:-}"
ENV_HERMES_REMOTE_USER="${HERMES_REMOTE_USER:-}"
ENV_HERMES_REMOTE_WORKDIR="${HERMES_REMOTE_WORKDIR:-}"

if [[ -f "${CONFIG}" ]]; then
  # shellcheck disable=SC1090
  source "${CONFIG}"
fi

RUN_ID="${1:-}"
if [[ -z "${RUN_ID}" ]]; then
  echo "usage: $0 RUN_ID" >&2
  exit 2
fi

RUN_HINT_DIR="${ROOT_DIR}/.hermes/runs/${RUN_ID}"
if [[ -z "${ENV_HERMES_REMOTE_WORKDIR}" && -f "${RUN_HINT_DIR}/remote-workdir.txt" ]]; then
  ENV_HERMES_REMOTE_WORKDIR="$(sed -n '1p' "${RUN_HINT_DIR}/remote-workdir.txt")"
fi

HERMES_REMOTE_HOST="${HERMES_REMOTE_HOST:-100.92.143.96}"
HERMES_REMOTE_PORT="${HERMES_REMOTE_PORT:-2222}"
HERMES_REMOTE_USER="${HERMES_REMOTE_USER:-lenovo}"
HERMES_REMOTE_WORKDIR="${HERMES_REMOTE_WORKDIR:-/home/lenovo/oskernel2025-x}"
HERMES_REMOTE_HOST="${ENV_HERMES_REMOTE_HOST:-${HERMES_REMOTE_HOST}}"
HERMES_REMOTE_PORT="${ENV_HERMES_REMOTE_PORT:-${HERMES_REMOTE_PORT}}"
HERMES_REMOTE_USER="${ENV_HERMES_REMOTE_USER:-${HERMES_REMOTE_USER}}"
HERMES_REMOTE_WORKDIR="${ENV_HERMES_REMOTE_WORKDIR:-${HERMES_REMOTE_WORKDIR}}"

REMOTE="${HERMES_REMOTE_USER}@${HERMES_REMOTE_HOST}"
LOCAL_RUN_DIR="${ROOT_DIR}/.hermes/runs/${RUN_ID}"
REMOTE_RUN_DIR="${HERMES_REMOTE_WORKDIR}/.hermes/runs/${RUN_ID}"

mkdir -p "${LOCAL_RUN_DIR}"

for name in codex.log run.sh exit-status.txt pid; do
  scp -P "${HERMES_REMOTE_PORT}" \
    "${REMOTE}:${REMOTE_RUN_DIR}/${name}" \
    "${LOCAL_RUN_DIR}/${name}" >/dev/null 2>&1 || true
done

if [[ ! -f "${LOCAL_RUN_DIR}/exit-status.txt" ]]; then
  echo "remote run has no exit-status.txt yet: ${RUN_ID}" >&2
  exit 1
fi

echo "Collected ${RUN_ID} into ${LOCAL_RUN_DIR}"
