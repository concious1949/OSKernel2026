#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="${ROOT_DIR}/.hermes/config.env"
ENV_HERMES_REMOTE_HOST="${HERMES_REMOTE_HOST:-}"
ENV_HERMES_REMOTE_PORT="${HERMES_REMOTE_PORT:-}"
ENV_HERMES_REMOTE_USER="${HERMES_REMOTE_USER:-}"
ENV_HERMES_REMOTE_WORKDIR="${HERMES_REMOTE_WORKDIR:-}"
ENV_HERMES_REMOTE_CODEX="${HERMES_REMOTE_CODEX:-}"
ENV_HERMES_CODEX_SANDBOX="${HERMES_CODEX_SANDBOX:-}"
ENV_HERMES_CODEX_BYPASS_APPROVALS="${HERMES_CODEX_BYPASS_APPROVALS:-}"
ENV_HERMES_CODEX_MODEL="${HERMES_CODEX_MODEL:-}"
ENV_HERMES_CODEX_REASONING_EFFORT="${HERMES_CODEX_REASONING_EFFORT:-}"
ENV_HERMES_CODEX_PROFILE="${HERMES_CODEX_PROFILE:-}"

if [[ -f "${CONFIG}" ]]; then
  # shellcheck disable=SC1090
  source "${CONFIG}"
fi

PACKET="${1:-}"
if [[ -z "${PACKET}" ]]; then
  echo "usage: $0 .hermes/outbox/TASK-XXX-YYYYMMDD-HHMMSS.md" >&2
  exit 2
fi

if [[ ! -f "${PACKET}" ]]; then
  echo "packet not found: ${PACKET}" >&2
  exit 2
fi

HERMES_REMOTE_HOST="${HERMES_REMOTE_HOST:-100.92.143.96}"
HERMES_REMOTE_PORT="${HERMES_REMOTE_PORT:-2222}"
HERMES_REMOTE_USER="${HERMES_REMOTE_USER:-lenovo}"
HERMES_REMOTE_WORKDIR="${HERMES_REMOTE_WORKDIR:-/home/lenovo/oskernel2025-x}"
HERMES_REMOTE_CODEX="${HERMES_REMOTE_CODEX:-codex}"
HERMES_CODEX_SANDBOX="${HERMES_CODEX_SANDBOX:-danger-full-access}"
HERMES_CODEX_BYPASS_APPROVALS="${HERMES_CODEX_BYPASS_APPROVALS:-1}"
HERMES_CODEX_MODEL="${HERMES_CODEX_MODEL:-}"
HERMES_CODEX_REASONING_EFFORT="${HERMES_CODEX_REASONING_EFFORT:-}"
HERMES_CODEX_PROFILE="${HERMES_CODEX_PROFILE:-}"

HERMES_REMOTE_HOST="${ENV_HERMES_REMOTE_HOST:-${HERMES_REMOTE_HOST}}"
HERMES_REMOTE_PORT="${ENV_HERMES_REMOTE_PORT:-${HERMES_REMOTE_PORT}}"
HERMES_REMOTE_USER="${ENV_HERMES_REMOTE_USER:-${HERMES_REMOTE_USER}}"
HERMES_REMOTE_WORKDIR="${ENV_HERMES_REMOTE_WORKDIR:-${HERMES_REMOTE_WORKDIR}}"
HERMES_REMOTE_CODEX="${ENV_HERMES_REMOTE_CODEX:-${HERMES_REMOTE_CODEX}}"
HERMES_CODEX_SANDBOX="${ENV_HERMES_CODEX_SANDBOX:-${HERMES_CODEX_SANDBOX}}"
HERMES_CODEX_BYPASS_APPROVALS="${ENV_HERMES_CODEX_BYPASS_APPROVALS:-${HERMES_CODEX_BYPASS_APPROVALS}}"
HERMES_CODEX_MODEL="${ENV_HERMES_CODEX_MODEL:-${HERMES_CODEX_MODEL}}"
HERMES_CODEX_REASONING_EFFORT="${ENV_HERMES_CODEX_REASONING_EFFORT:-${HERMES_CODEX_REASONING_EFFORT}}"
HERMES_CODEX_PROFILE="${ENV_HERMES_CODEX_PROFILE:-${HERMES_CODEX_PROFILE}}"

REMOTE="${HERMES_REMOTE_USER}@${HERMES_REMOTE_HOST}"
PACKET_BASENAME="$(basename "${PACKET}")"
RUN_ID="${PACKET_BASENAME%.md}"
LOCAL_RUN_DIR="${ROOT_DIR}/.hermes/runs/${RUN_ID}"
REMOTE_RUN_DIR="${HERMES_REMOTE_WORKDIR}/.hermes/runs/${RUN_ID}"
REMOTE_PACKET="${HERMES_REMOTE_WORKDIR}/.hermes/inbox/${PACKET_BASENAME}"

mkdir -p "${LOCAL_RUN_DIR}"
printf '%s\n' "${HERMES_REMOTE_WORKDIR}" > "${LOCAL_RUN_DIR}/remote-workdir.txt"
printf '%s\n' "${REMOTE_RUN_DIR}/codex.log" > "${LOCAL_RUN_DIR}/remote-log.txt"

ssh -n -p "${HERMES_REMOTE_PORT}" "${REMOTE}" \
  "mkdir -p '${HERMES_REMOTE_WORKDIR}/.hermes/inbox' '${REMOTE_RUN_DIR}'"

scp -P "${HERMES_REMOTE_PORT}" "${PACKET}" "${REMOTE}:${REMOTE_PACKET}"

REMOTE_SCRIPT="$(mktemp)"
trap 'rm -f "${REMOTE_SCRIPT}"' EXIT

{
  printf 'set -euo pipefail\n'
  printf 'cd %q\n' "${HERMES_REMOTE_WORKDIR}"
  printf 'CODEX_ARGS=(exec --cd %q --sandbox %q)\n' "${HERMES_REMOTE_WORKDIR}" "${HERMES_CODEX_SANDBOX}"
  if [[ "${HERMES_CODEX_BYPASS_APPROVALS}" == "1" ]]; then
    printf 'CODEX_ARGS+=(--dangerously-bypass-approvals-and-sandbox)\n'
  fi
  if [[ -n "${HERMES_CODEX_MODEL}" ]]; then
    printf 'CODEX_ARGS+=(--model %q)\n' "${HERMES_CODEX_MODEL}"
  fi
  if [[ -n "${HERMES_CODEX_REASONING_EFFORT}" ]]; then
    printf 'CODEX_ARGS+=(-c %q)\n' "model_reasoning_effort=\"${HERMES_CODEX_REASONING_EFFORT}\""
  fi
  if [[ -n "${HERMES_CODEX_PROFILE}" ]]; then
    printf 'CODEX_ARGS+=(--profile %q)\n' "${HERMES_CODEX_PROFILE}"
  fi
  printf 'CODEX_ARGS+=(-)\n'
  printf '%q "${CODEX_ARGS[@]}" < %q\n' "${HERMES_REMOTE_CODEX}" "${REMOTE_PACKET}"
} > "${REMOTE_SCRIPT}"

cp "${REMOTE_SCRIPT}" "${LOCAL_RUN_DIR}/run.sh"
scp -P "${HERMES_REMOTE_PORT}" "${REMOTE_SCRIPT}" "${REMOTE}:${REMOTE_RUN_DIR}/run.sh"

ssh -n -p "${HERMES_REMOTE_PORT}" "${REMOTE}" \
  "rm -f '${REMOTE_RUN_DIR}/exit-status.txt' '${REMOTE_RUN_DIR}/pid'; nohup bash -lc 'bash '\\''${REMOTE_RUN_DIR}/run.sh'\\'' > '\\''${REMOTE_RUN_DIR}/codex.log'\\'' 2>&1; echo \$? > '\\''${REMOTE_RUN_DIR}/exit-status.txt'\\''' >/dev/null 2>&1 & echo \$! > '${REMOTE_RUN_DIR}/pid'"

remote_pid="$(
  ssh -n -p "${HERMES_REMOTE_PORT}" "${REMOTE}" \
    "cat '${REMOTE_RUN_DIR}/pid' 2>/dev/null || true"
)"

if [[ -z "${remote_pid}" ]]; then
  echo "remote pid file was not created for ${RUN_ID}" >&2
  exit 10
fi

ssh -n -p "${HERMES_REMOTE_PORT}" "${REMOTE}" \
  "test -f '${REMOTE_RUN_DIR}/run.sh' && test -f '${REMOTE_RUN_DIR}/codex.log' && kill -0 '${remote_pid}' 2>/dev/null"

scripts/hermes-status-from-run.sh "${RUN_ID}" running >/dev/null
scripts/hermes-kanban-sync.sh >/dev/null 2>&1 || true

echo "Hermes run started: ${RUN_ID}"
echo "Remote pid: ${remote_pid}"
echo "Local run: ${LOCAL_RUN_DIR}"
echo "Remote log: ${REMOTE_RUN_DIR}/codex.log"
