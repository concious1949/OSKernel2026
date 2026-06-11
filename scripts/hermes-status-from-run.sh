#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUNS_DIR="${ROOT_DIR}/.hermes/runs"
OUTBOX_DIR="${ROOT_DIR}/.hermes/outbox"
STATUS_DIR="${ROOT_DIR}/.hermes/status"
STATUS_JSON="${STATUS_DIR}/current.json"
RUN_ID="${1:-}"
FORCED_STATUS="${2:-}"
PYTHON_BIN="${HERMES_PYTHON:-/usr/bin/python3}"

mkdir -p "${STATUS_DIR}"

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

if [[ "${HERMES_REFRESH_REMOTE:-1}" != "0" ]]; then
  "${ROOT_DIR}/scripts/hermes-refresh-run.sh" "${RUN_ID}" >/dev/null 2>&1 || true
fi

"${PYTHON_BIN}" - "${ROOT_DIR}" "${RUN_ID}" "${FORCED_STATUS}" > "${STATUS_JSON}" <<'PY'
import json
import pathlib
import sys
import time

root = pathlib.Path(sys.argv[1])
run_id = sys.argv[2]
forced_status = sys.argv[3]
run_dir = root / ".hermes" / "runs" / run_id
log_path = run_dir / "codex.log"
exit_path = run_dir / "exit-status.txt"
packet_path = root / ".hermes" / "outbox" / f"{run_id}.md"
remote_log_hint_path = run_dir / "remote-log.txt"
remote_state_path = run_dir / "remote-state.json"

task = run_id
if run_id.startswith("TASK-"):
    parts = run_id.split("-", 2)
    if len(parts) >= 2:
        task = f"{parts[0]}-{parts[1]}"
elif run_id.startswith("DRYRUN-"):
    parts = run_id.split("-", 2)
    if len(parts) >= 2:
        task = f"{parts[0]}-{parts[1]}"

remote_state = {}
if remote_state_path.exists():
    try:
        remote_state = json.loads(remote_state_path.read_text(encoding="utf-8", errors="replace"))
    except json.JSONDecodeError:
        remote_state = {}

if forced_status:
    status = forced_status
elif exit_path.exists():
    status = exit_path.read_text(encoding="utf-8", errors="replace").strip() or "running"
elif remote_state.get("processAlive") is False:
    status = "stale"
elif remote_state.get("sshStatus") not in (None, 0):
    status = "unknown"
else:
    status = "running"

log_text = ""
if log_path.exists():
    with log_path.open("rb") as f:
        f.seek(0, 2)
        size = f.tell()
        f.seek(max(0, size - 262144))
        log_text = f.read().decode("utf-8", errors="replace")

def first_prefix(prefix: str) -> str:
    for line in log_text.splitlines():
        if line.startswith(prefix):
            return line[len(prefix):].strip()
    return ""

remote_log = f"/home/lenovo/oskernel2025-x/.hermes/runs/{run_id}/codex.log"
if remote_log_hint_path.exists():
    hinted = remote_log_hint_path.read_text(encoding="utf-8", errors="replace").strip()
    if hinted:
        remote_log = hinted

data = {
    "lastUpdated": time.strftime("%Y-%m-%d %H:%M:%S %Z"),
    "runId": run_id,
    "task": task,
    "status": status,
    "localLog": str(log_path),
    "remoteLog": remote_log,
    "remoteState": remote_state,
    "packet": str(packet_path),
    "sessionId": first_prefix("session id: "),
    "model": first_prefix("model: "),
    "provider": first_prefix("provider: "),
    "workdir": first_prefix("workdir: "),
    "flow": [
        {"agent": "Local Codex", "role": "creates packet", "state": "done"},
        {"agent": "Hermes", "role": "scp + ssh dispatch", "state": "done"},
        {
            "agent": "Remote WSL Codex",
            "role": "executes task",
            "state": "running" if status == "running" else ("done" if status == "0" else "attention"),
        },
        {
            "agent": "Hermes",
            "role": "collects logs/result",
            "state": "waiting" if status == "running" else "done",
        },
    ],
    "logTail": "" if status == "running" else "\n".join(log_text.splitlines()[-80:]),
}
print(json.dumps(data, ensure_ascii=False, indent=2))
PY

echo "${STATUS_JSON}"
