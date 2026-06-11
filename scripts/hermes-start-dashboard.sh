#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STATUS_DIR="${ROOT_DIR}/.hermes/status"
DASHBOARD_DIR="${ROOT_DIR}/.hermes/dashboard"
WATCH_INTERVAL="${1:-5}"
HTTP_PORT="${HERMES_DASHBOARD_PORT:-9120}"

mkdir -p "${STATUS_DIR}" "${DASHBOARD_DIR}"

stop_pid_file() {
  local pid_file="$1"
  local label="$2"
  if [[ ! -f "${pid_file}" ]]; then
    return 0
  fi
  local pid
  pid="$(tr -d '\r\n' < "${pid_file}")"
  if [[ -z "${pid}" ]]; then
    rm -f "${pid_file}"
    return 0
  fi
  if kill -0 "${pid}" 2>/dev/null; then
    kill "${pid}" 2>/dev/null || true
    for _ in 1 2; do
      sleep 0.25
      kill -0 "${pid}" 2>/dev/null || break
    done
    if kill -0 "${pid}" 2>/dev/null; then
      kill -9 "${pid}" 2>/dev/null || true
    fi
    echo "stopped stale ${label} pid ${pid}"
  fi
  rm -f "${pid_file}"
}

stop_pid_file "${STATUS_DIR}/dashboard-watch.pid" "dashboard watch"
stop_pid_file "${STATUS_DIR}/dashboard-http.pid" "dashboard http"

nohup "${ROOT_DIR}/scripts/hermes-update-dashboard.sh" --watch "${WATCH_INTERVAL}" \
  > "${STATUS_DIR}/dashboard-watch.log" 2>&1 &
echo "$!" > "${STATUS_DIR}/dashboard-watch.pid"

port="${HTTP_PORT}"
for _ in 1 2 3 4 5; do
  if python3 - "$port" <<'PY' >/dev/null 2>&1
import socket
import sys

port = int(sys.argv[1])
sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
try:
    sock.bind(("127.0.0.1", port))
finally:
    sock.close()
PY
  then
    break
  fi
  port=$((port + 1))
done

(
  cd "${ROOT_DIR}/.hermes"
  exec python3 -m http.server "${port}" --bind 127.0.0.1
) > "${STATUS_DIR}/dashboard-http.log" 2>&1 &
echo "$!" > "${STATUS_DIR}/dashboard-http.pid"
printf '%s\n' "${port}" > "${STATUS_DIR}/dashboard-http.port"

echo "Hermes project dashboard watch pid: $(cat "${STATUS_DIR}/dashboard-watch.pid")"
echo "Hermes project dashboard URL: http://127.0.0.1:${port}/dashboard/"
