#!/usr/bin/env bash
# hermes-progress.sh — one-shot (or watching) progress view across the local
# queue, the latest Hermes run, and the LIVE remote WSL executor.
#
# Usage:
#   scripts/hermes-progress.sh              # one CLI snapshot
#   scripts/hermes-progress.sh --html       # snapshot + write dashboard HTML
#   scripts/hermes-progress.sh --watch [N]  # refresh every N seconds (default
#                                           # 30), also rewriting the HTML
#
# HTML output: .hermes/dashboard/progress.html (auto-refreshes itself).
# All remote probes are read-only and time-bounded; if SSH is down the local
# sections still render and the remote section says OFFLINE.

set -uo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
QUEUE_MD="${ROOT_DIR}/TASK_QUEUE.md"
RUNS_DIR="${ROOT_DIR}/.hermes/runs"
DASH_DIR="${ROOT_DIR}/.hermes/dashboard"
HTML_OUT="${DASH_DIR}/progress.html"
SCORES_CSV="${ROOT_DIR}/.hermes/oj-scores.csv"

# shellcheck disable=SC1091
[ -f "${ROOT_DIR}/.hermes/config.env" ] && . "${ROOT_DIR}/.hermes/config.env"
R_HOST="${HERMES_REMOTE_HOST:-100.92.143.96}"
R_PORT="${HERMES_REMOTE_PORT:-2222}"
R_USER="${HERMES_REMOTE_USER:-lenovo}"
R_WORKDIR="${HERMES_REMOTE_WORKDIR:-/home/lenovo/oskernel2025-x}"
SSH_OPTS="-o BatchMode=yes -o ConnectTimeout=5 -o ServerAliveInterval=5"

MODE="once"; INTERVAL=30; WANT_HTML=0; CLEAR_SCREEN=0
case "${1:-}" in
  --watch) MODE="watch"; INTERVAL="${2:-30}"; WANT_HTML=1; CLEAR_SCREEN=1 ;;
  --watch-log) MODE="watch"; INTERVAL="${2:-30}"; WANT_HTML=1 ;;
  --html)  WANT_HTML=1 ;;
esac

latest_run_dir() {
  ls -td "${RUNS_DIR}"/TASK-* 2>/dev/null | head -1
}

queue_board() {
  # Print "STATUS  TASK-ID  TITLE" for every card in TASK_QUEUE.md.
  awk '
    /^### TASK-/ {
      if (id != "") printf "%-12s %-10s %s\n", st, id, ti
      line=$0; sub(/^### /,"",line)
      id=line; sub(/:.*/,"",id)
      ti=line; sub(/^[^:]*: */,"",ti); if (length(ti)>58) ti=substr(ti,1,55)"..."
      st="?"
    }
    /^Status:/ && id != "" && st=="?" { st=$2 }
    END { if (id != "") printf "%-12s %-10s %s\n", st, id, ti }
  ' "${QUEUE_MD}"
}

remote_snapshot() {
  # One bounded SSH round-trip gathering everything we need.
  ssh ${SSH_OPTS} -p "${R_PORT}" "${R_USER}@${R_HOST}" \
    "RW='${R_WORKDIR}'" 'bash -s' <<'REMOTE' 2>/dev/null
set -u
echo "=== REMOTE PROCESSES ==="
ps -eo pid,etime,comm,args --no-headers 2>/dev/null \
  | grep -E "codex|qemu-system" | grep -v grep \
  | awk '{printf "%-8s %-12s %s\n", $1, $2, substr($0, index($0,$3), 110)}'
echo "=== REMOTE RUN LOGS (newest first) ==="
ls -t "$RW"/.hermes/runs/*/codex.log 2>/dev/null | head -2 | while read -r f; do
  echo "--- $f ($(date -r "$f" '+%H:%M:%S')) last codex message:"
  awk '/^codex$/{m=""; getline; while ($0 !~ /^\[/ && $0 != "" || m=="") {m=m $0 "\n"; if (getline <= 0) break}} END{printf "%s", m}' "$f" 2>/dev/null | tail -6
done
echo "=== FULL-RUN LOGS ==="
ls -t "$RW"/*full*.log "$RW"/.hermes/*full*.log /tmp/*full*.log /tmp/task*/*full*.log 2>/dev/null | head -6 | while read -r f; do
  printf "%s  %s  %sB\n" "$(date -r "$f" '+%m-%d %H:%M:%S')" "$f" "$(stat -c %s "$f" 2>/dev/null)"
done
NEWEST=$(ls -t "$RW"/*full*.log "$RW"/.hermes/*full*.log /tmp/*full*.log /tmp/task*/*full*.log 2>/dev/null | head -1)
if [ -n "${NEWEST:-}" ]; then
  echo "=== NEWEST FULL LOG: $NEWEST ==="
  echo "last GROUP marker : $(grep -a 'OS COMP TEST GROUP' "$NEWEST" | tail -1)"
  echo "watchdog lines    : $(grep -ac 'initproc watchdog' "$NEWEST")"
  echo "busybox success   : $(grep -ac 'testcase busybox .* success' "$NEWEST")"
  echo "lua success       : $(grep -ac 'testcase lua .* success' "$NEWEST")"
  echo "libctest Pass!    : $(grep -ac '^Pass!' "$NEWEST")"
  echo "LTP RUN lines     : $(grep -ac 'RUN LTP CASE' "$NEWEST")"
  echo "LTP ret=0         : $(grep -ac 'FAIL LTP CASE .* : 0$' "$NEWEST")"
  echo "panic/page error  : $(grep -aEc 'panic|kernel page error' "$NEWEST")"
  echo "--- tail ---"
  tail -4 "$NEWEST" | cut -c1-120
fi
REMOTE
}

render() {
  local now run_dir run_id alive pid board
  now="$(date '+%Y-%m-%d %H:%M:%S')"
  run_dir="$(latest_run_dir)"
  run_id="$(basename "${run_dir:-none}")"
  board="$(queue_board)"
  alive="?"; pid="?"
  if [ -n "${run_dir}" ] && [ -f "${run_dir}/remote-state.json" ]; then
    alive=$(grep -o '"processAlive": *[a-z]*' "${run_dir}/remote-state.json" | awk '{print $2}')
    pid=$(grep -o '"pid": *"[0-9]*"' "${run_dir}/remote-state.json" | grep -o '[0-9]*')
  fi
  echo "================= HERMES PROGRESS  ${now} ================="
  echo ""
  echo "## TASK QUEUE BOARD"
  # Hide historical M0/M1 cards (TASK-001..022) regardless of final status.
  printf '%s\n' "${board}" | grep -vE '^[a-z_?]+ +TASK-0(0[0-9]|1[0-9]|2[0-2]) ' || true
  echo "   (historical tasks 001-022 hidden; see TASK_QUEUE.md)"
  echo ""
  echo "## LATEST HERMES RUN"
  echo "run        : ${run_id}"
  echo "remote pid : ${pid}  alive=${alive}  (from last remote-state refresh)"
  if [ -n "${run_dir}" ] && [ -f "${run_dir}/codex.log" ]; then
    echo "local codex.log updated: $(date -r "${run_dir}/codex.log" '+%H:%M:%S')"
  fi
  echo ""
  echo "## REMOTE LIVE (${R_USER}@${R_HOST}:${R_PORT} ${R_WORKDIR})"
  if ! remote_snapshot; then
    echo "REMOTE OFFLINE or SSH failed (probes are read-only; retry later)."
  fi
  echo ""
  if [ -f "${SCORES_CSV}" ]; then
    echo "## OJ SCORE HISTORY"
    sed 's/,/  |  /g' "${SCORES_CSV}"
    echo ""
  fi
  local next_pending active_blocker
  next_pending=$(printf '%s\n' "${board}" | awk '$1=="pending"{print $2; exit}')
  active_blocker=$(printf '%s\n' "${board}" | awk '$1=="blocked" && $2 ~ /^TASK-0(12|23)$/ {print $2; exit}')
  echo "## SUGGESTED NEXT ACTION"
  if [ "${alive}" = "true" ]; then
    echo "A run is active — let it finish. Re-check: scripts/hermes-progress.sh"
  elif [ -n "${active_blocker}" ]; then
    echo "Blocked on ${active_blocker}; do not dispatch later tasks without explicit override."
  elif [ -n "${next_pending}" ]; then
    echo "scripts/hermes-run-task.sh ${next_pending}"
  else
    echo "No pending task found in TASK_QUEUE.md."
  fi
}

render_html() {
  mkdir -p "${DASH_DIR}"
  {
    echo '<!DOCTYPE html><html><head><meta charset="utf-8">'
    echo "<meta http-equiv=\"refresh\" content=\"${INTERVAL}\">"
    echo '<title>Hermes Progress</title>'
    echo '<style>body{background:#111;color:#d6d6d6;font:13px/1.45 "SF Mono",Menlo,monospace;padding:18px}'
    echo 'pre{white-space:pre-wrap} .g{color:#7ec699}.r{color:#e06c75}.y{color:#e5c07b}</style></head><body><pre>'
    render | sed -e 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g' \
      -e 's/\(completed\)/<span class="g">\1<\/span>/' \
      -e 's/\(in_progress\|pending\)/<span class="y">\1<\/span>/' \
      -e 's/\(blocked\|failed\|panic\|OFFLINE\)/<span class="r">\1<\/span>/'
    echo '</pre></body></html>'
  } > "${HTML_OUT}.tmp" && mv "${HTML_OUT}.tmp" "${HTML_OUT}"
}

if [ "${MODE}" = "watch" ]; then
  echo "Watching every ${INTERVAL}s. HTML: ${HTML_OUT} (Ctrl-C to stop)"
  while true; do
    if [ "${CLEAR_SCREEN}" = "1" ]; then
      clear 2>/dev/null || true
    fi
    render
    render_html
    sleep "${INTERVAL}"
  done
else
  render
  if [ "${WANT_HTML}" = "1" ]; then
    render_html
    echo ""
    echo "HTML written: ${HTML_OUT}"
  fi
fi
