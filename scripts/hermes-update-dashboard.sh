#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUNS_DIR="${ROOT_DIR}/.hermes/runs"
STATUS_DIR="${ROOT_DIR}/.hermes/status"
DASHBOARD_DIR="${ROOT_DIR}/.hermes/dashboard"
STATUS_JSON="${STATUS_DIR}/current.json"
INDEX_MD="${STATUS_DIR}/runs-index.md"
WATCH_MODE="${1:-}"
WATCH_INTERVAL="${2:-5}"
PYTHON_BIN="${HERMES_PYTHON:-/usr/bin/python3}"

mkdir -p "${STATUS_DIR}" "${DASHBOARD_DIR}"

json_escape() {
  "${PYTHON_BIN}" -c 'import json,sys; print(json.dumps(sys.argv[1]))' "$1"
}

kanban_sync_once() {
  if [[ "${HERMES_DASHBOARD_SYNC_KANBAN:-1}" == "0" ]]; then
    return 0
  fi
  "${PYTHON_BIN}" - "${HERMES_KANBAN_SYNC_TIMEOUT:-8}" \
    "${ROOT_DIR}/scripts/hermes-kanban-sync.sh" <<'PY' >/dev/null 2>&1 || true
import subprocess
import sys

timeout = float(sys.argv[1])
cmd = sys.argv[2:]
subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=timeout, check=False)
PY
}

update_once() {
  latest_run=""
  if [[ -d "${RUNS_DIR}" ]]; then
    for run_dir in "${RUNS_DIR}"/*; do
      [[ -d "${run_dir}" ]] || continue
      if [[ -z "${latest_run}" || "${run_dir}" -nt "${latest_run}" ]]; then
        latest_run="${run_dir}"
      fi
    done
  fi

  run_id=""
  last_updated="$(date '+%Y-%m-%d %H:%M:%S %Z')"

  if [[ -n "${latest_run}" ]]; then
    run_id="$(basename "${latest_run}")"
    "${ROOT_DIR}/scripts/hermes-status-from-run.sh" "${run_id}" >/dev/null 2>&1 || true
  else
    {
      printf '{\n'
      printf '  "lastUpdated": %s,\n' "$(json_escape "${last_updated}")"
      printf '  "runId": "",\n'
      printf '  "task": "",\n'
      printf '  "status": "idle",\n'
      printf '  "localLog": "",\n'
      printf '  "remoteLog": "",\n'
      printf '  "packet": "",\n'
      printf '  "sessionId": "",\n'
      printf '  "model": "",\n'
      printf '  "provider": "",\n'
      printf '  "workdir": "",\n'
      printf '  "flow": [],\n'
      printf '  "logTail": ""\n'
      printf '}\n'
    } > "${STATUS_JSON}"
  fi

  {
    printf '# Hermes Runs\n\n'
    printf 'Updated: %s\n\n' "${last_updated}"
    if [[ -d "${RUNS_DIR}" ]]; then
      for dir in "${RUNS_DIR}"/*; do
        [[ -d "${dir}" ]] || continue
        id="$(basename "${dir}")"
        status="running"
        [[ -f "${dir}/exit-status.txt" ]] && status="$(tr -d '\n' < "${dir}/exit-status.txt")"
        printf -- '- `%s` status=%s log=`%s`\n' "${id}" "${status}" "${dir}/codex.log"
      done
    fi
  } > "${INDEX_MD}"
}

cat > "${DASHBOARD_DIR}/index.html" <<'HTML'
<!doctype html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Hermes Dashboard</title>
  <style>
    :root {
      color-scheme: dark;
      --bg: #101214;
      --panel: #171b1f;
      --line: #2a3036;
      --text: #e7ecef;
      --muted: #8d9aa3;
      --green: #5dd39e;
      --amber: #f6bd60;
      --red: #ef6f6c;
      --blue: #7db7ff;
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      background: var(--bg);
      color: var(--text);
      font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
      letter-spacing: 0;
    }
    main { max-width: 1180px; margin: 0 auto; padding: 28px; }
    header {
      display: flex;
      align-items: baseline;
      justify-content: space-between;
      gap: 16px;
      border-bottom: 1px solid var(--line);
      padding-bottom: 16px;
    }
    h1 { font-size: 22px; margin: 0; font-weight: 700; }
    .stamp { color: var(--muted); font-size: 12px; }
    .links { display: flex; gap: 10px; flex-wrap: wrap; margin-top: 16px; }
    .links a {
      color: var(--blue);
      border: 1px solid var(--line);
      border-radius: 6px;
      padding: 7px 10px;
      text-decoration: none;
      font-size: 12px;
      background: rgba(125,183,255,.06);
    }
    .grid {
      display: grid;
      grid-template-columns: 1fr 1.35fr;
      gap: 16px;
      margin-top: 16px;
    }
    section {
      background: var(--panel);
      border: 1px solid var(--line);
      border-radius: 8px;
      padding: 16px;
    }
    h2 { margin: 0 0 12px; font-size: 13px; color: var(--muted); font-weight: 700; text-transform: uppercase; }
    .kv { display: grid; grid-template-columns: 120px 1fr; gap: 8px 12px; font-size: 13px; }
    .key { color: var(--muted); }
    .value { overflow-wrap: anywhere; }
    .status {
      display: inline-flex;
      align-items: center;
      min-height: 24px;
      padding: 2px 8px;
      border: 1px solid var(--line);
      border-radius: 999px;
      font-size: 12px;
    }
    .running { color: var(--amber); }
    .done { color: var(--green); }
    .attention { color: var(--red); }
    .flow { display: grid; gap: 10px; }
    .node {
      display: grid;
      grid-template-columns: 18px 1fr auto;
      gap: 10px;
      align-items: center;
      border-top: 1px solid var(--line);
      padding-top: 10px;
      font-size: 13px;
    }
    .dot {
      width: 10px;
      height: 10px;
      border-radius: 50%;
      background: var(--muted);
    }
    .node.done .dot { background: var(--green); }
    .node.running .dot { background: var(--amber); box-shadow: 0 0 0 5px rgba(246,189,96,.08); }
    .node.attention .dot { background: var(--red); }
    .node.waiting .dot { background: var(--blue); }
    pre {
      margin: 0;
      min-height: 440px;
      max-height: 62vh;
      overflow: auto;
      white-space: pre-wrap;
      font-size: 12px;
      line-height: 1.45;
      color: #d6dde2;
    }
    code { color: #d6dde2; }
    @media (max-width: 860px) {
      main { padding: 18px; }
      .grid { grid-template-columns: 1fr; }
      header { display: block; }
      .stamp { margin-top: 8px; }
    }
  </style>
</head>
<body>
  <main>
    <header>
      <h1>Hermes Dashboard</h1>
      <div class="stamp" id="updated">loading</div>
    </header>
    <nav class="links">
      <a href="progress.html">Live Progress</a>
      <a href="../status/current.json">Raw Status JSON</a>
      <a href="../status/runs-index.md">Runs Index</a>
    </nav>
    <div class="grid">
      <div>
        <section>
          <h2>Current Run</h2>
          <div class="kv">
            <div class="key">Task</div><div class="value" id="task"></div>
            <div class="key">Run</div><div class="value" id="run"></div>
            <div class="key">Status</div><div class="value"><span class="status" id="status"></span></div>
            <div class="key">Session</div><div class="value" id="sessionId"></div>
            <div class="key">Model</div><div class="value" id="model"></div>
            <div class="key">Provider</div><div class="value" id="provider"></div>
            <div class="key">Workdir</div><div class="value" id="workdir"></div>
            <div class="key">Packet</div><div class="value" id="packet"></div>
            <div class="key">Local Log</div><div class="value" id="localLog"></div>
            <div class="key">Remote Log</div><div class="value" id="remoteLog"></div>
          </div>
        </section>
        <section style="margin-top:16px">
          <h2>Agent Flow</h2>
          <div class="flow" id="flow"></div>
        </section>
      </div>
      <section>
        <h2>Log Tail</h2>
        <pre id="log"></pre>
      </section>
    </div>
  </main>
  <script>
    async function load() {
      const response = await fetch('../status/current.json?ts=' + Date.now());
      const data = await response.json();
      document.getElementById('updated').textContent = 'updated ' + data.lastUpdated;
      document.getElementById('task').textContent = data.task || '-';
      document.getElementById('run').textContent = data.runId || '-';
      document.getElementById('packet').textContent = data.packet || '-';
      document.getElementById('sessionId').textContent = data.sessionId || '-';
      document.getElementById('model').textContent = data.model || '-';
      document.getElementById('provider').textContent = data.provider || '-';
      document.getElementById('workdir').textContent = data.workdir || '-';
      document.getElementById('localLog').textContent = data.localLog || '-';
      document.getElementById('remoteLog').textContent = data.remoteLog || '-';
      const status = document.getElementById('status');
      status.textContent = data.status || '-';
      status.className = 'status ' + (data.status === '0' ? 'done' : data.status === 'running' ? 'running' : 'attention');
      const flow = document.getElementById('flow');
      flow.innerHTML = '';
      for (const item of data.flow || []) {
        const node = document.createElement('div');
        node.className = 'node ' + item.state;
        node.innerHTML = `<span class="dot"></span><div><strong>${item.agent}</strong><br><span class="key">${item.role}</span></div><code>${item.state}</code>`;
        flow.appendChild(node);
      }
      document.getElementById('log').textContent = data.logTail || '';
    }
    load();
    setInterval(load, 5000);
  </script>
</body>
</html>
HTML

if [[ "${WATCH_MODE}" == "--watch" ]]; then
  while true; do
    update_once
    kanban_sync_once
    sleep "${WATCH_INTERVAL}"
  done
else
  update_once
  kanban_sync_once
  echo "${STATUS_JSON}"
  echo "${DASHBOARD_DIR}/index.html"
fi
