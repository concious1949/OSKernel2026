#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUNS_DIR="${ROOT_DIR}/.hermes/runs"
CONFIG="${ROOT_DIR}/.hermes/config.env"
ENV_HERMES_REMOTE_HOST="${HERMES_REMOTE_HOST:-}"
ENV_HERMES_REMOTE_PORT="${HERMES_REMOTE_PORT:-}"
ENV_HERMES_REMOTE_USER="${HERMES_REMOTE_USER:-}"
ENV_HERMES_REMOTE_WORKDIR="${HERMES_REMOTE_WORKDIR:-}"
PYTHON_BIN="${HERMES_PYTHON:-/usr/bin/python3}"

if [[ -f "${CONFIG}" ]]; then
  # shellcheck disable=SC1090
  source "${CONFIG}"
fi

RUN_ID="${1:-}"
if [[ -z "${RUN_ID}" ]]; then
  latest_run=""
  if [[ -d "${RUNS_DIR}" ]]; then
    for run_dir in "${RUNS_DIR}"/*; do
      [[ -d "${run_dir}" ]] || continue
      if [[ -z "${latest_run}" || "${run_dir}" -nt "${latest_run}" ]]; then
        latest_run="${run_dir}"
      fi
    done
  fi
  if [[ -n "${latest_run}" ]]; then
    RUN_ID="$(basename "${latest_run}")"
  fi
fi

if [[ -z "${RUN_ID}" ]]; then
  echo "no Hermes run found" >&2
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

REMOTE_PROBE=$(cat <<'REMOTE'
set -eu
RUN_DIR="$1"
printf 'checked_at=%s\n' "$(date '+%Y-%m-%d %H:%M:%S %Z' 2>/dev/null || date)"
printf 'remote_run_dir=%s\n' "${RUN_DIR}"
if [[ ! -d "${RUN_DIR}" ]]; then
  printf 'run_dir_exists=0\n'
  exit 0
fi
printf 'run_dir_exists=1\n'
pid=""
if [[ -f "${RUN_DIR}/pid" ]]; then
  pid="$(tr -d '\r\n' < "${RUN_DIR}/pid")"
fi
printf 'pid=%s\n' "${pid}"
if [[ -f "${RUN_DIR}/exit-status.txt" ]]; then
  printf 'exit_status_present=1\n'
  printf 'exit_status=%s\n' "$(tr -d '\r\n' < "${RUN_DIR}/exit-status.txt")"
else
  printf 'exit_status_present=0\n'
  printf 'exit_status=\n'
fi
if [[ -n "${pid}" ]]; then
  if kill -0 "${pid}" 2>/dev/null; then
    printf 'process_alive=1\n'
  else
    printf 'process_alive=0\n'
  fi
else
  printf 'process_alive=unknown\n'
fi
REMOTE
)

"${PYTHON_BIN}" - \
  "${LOCAL_RUN_DIR}" \
  "${HERMES_REMOTE_PORT}" \
  "${REMOTE}" \
  "${REMOTE_RUN_DIR}" \
  "${HERMES_SSH_CONNECT_TIMEOUT:-5}" \
  "${HERMES_REFRESH_TIMEOUT:-12}" \
  "${REMOTE_PROBE}" <<'PY'
import json
import pathlib
import subprocess
import sys
import time

run_dir = pathlib.Path(sys.argv[1])
port = sys.argv[2]
remote = sys.argv[3]
remote_run_dir = sys.argv[4]
connect_timeout = sys.argv[5]
refresh_timeout = float(sys.argv[6])
remote_probe = sys.argv[7]

run_dir.mkdir(parents=True, exist_ok=True)

cmd = [
    "ssh",
    "-p",
    port,
    "-o",
    "BatchMode=yes",
    "-o",
    f"ConnectTimeout={connect_timeout}",
    "-o",
    "ServerAliveInterval=3",
    "-o",
    "ServerAliveCountMax=1",
    remote,
    "bash",
    "-s",
    "--",
    remote_run_dir,
]

timed_out = False
try:
    completed = subprocess.run(
        cmd,
        input=remote_probe,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        timeout=refresh_timeout,
        check=False,
    )
    ssh_status = completed.returncode
    raw = completed.stdout
    error = completed.stderr
except subprocess.TimeoutExpired as exc:
    timed_out = True
    ssh_status = 124
    stdout = exc.stdout or ""
    stderr = exc.stderr or ""
    if isinstance(stdout, bytes):
        stdout = stdout.decode("utf-8", errors="replace")
    if isinstance(stderr, bytes):
        stderr = stderr.decode("utf-8", errors="replace")
    raw = stdout
    error = f"refresh timed out after {refresh_timeout:g}s\n{stderr}"

(run_dir / "remote-refresh.txt").write_text(raw, encoding="utf-8")
(run_dir / "remote-refresh.err").write_text(error, encoding="utf-8")

data = {}
for line in raw.splitlines():
    if "=" in line:
        key, value = line.split("=", 1)
        data[key] = value

if ssh_status == 0 and data.get("run_dir_exists") == "1":
    pid = data.get("pid", "")
    pid_path = run_dir / "pid"
    if pid:
        pid_path.write_text(pid + "\n", encoding="utf-8")
    elif pid_path.exists():
        pid_path.unlink()

    exit_path = run_dir / "exit-status.txt"
    if data.get("exit_status_present") == "1":
        exit_path.write_text((data.get("exit_status") or "") + "\n", encoding="utf-8")
    elif exit_path.exists():
        exit_path.unlink()

process_raw = data.get("process_alive")
if process_raw == "1":
    process_alive = True
elif process_raw == "0":
    process_alive = False
else:
    process_alive = None

state = {
    "checkedAt": time.strftime("%Y-%m-%d %H:%M:%S %Z"),
    "sshStatus": ssh_status,
    "remoteRunDir": data.get("remote_run_dir"),
    "remoteRunDirExists": data.get("run_dir_exists") == "1",
    "pid": data.get("pid") or None,
    "exitStatusPresent": data.get("exit_status_present") == "1",
    "exitStatus": data.get("exit_status") if data.get("exit_status_present") == "1" else None,
    "processAlive": process_alive,
    "timedOut": timed_out,
    "error": None if ssh_status == 0 else (error or raw)[-2000:],
}
(run_dir / "remote-state.json").write_text(
    json.dumps(state, ensure_ascii=False, indent=2) + "\n",
    encoding="utf-8",
)
PY

SSH_STATUS="$("${PYTHON_BIN}" - "${LOCAL_RUN_DIR}/remote-state.json" <<'PY'
import json
import sys
with open(sys.argv[1], "r", encoding="utf-8") as f:
    print(json.load(f).get("sshStatus", 1))
PY
)"

if [[ "${SSH_STATUS}" != "0" ]]; then
  echo "remote refresh failed for ${RUN_ID}" >&2
  exit "${SSH_STATUS}"
fi

echo "Refreshed ${RUN_ID}"
