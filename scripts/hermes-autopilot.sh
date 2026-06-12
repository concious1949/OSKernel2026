#!/usr/bin/env bash
# hermes-autopilot.sh — the zero-token machine layer of the autonomy loop.
# Designed to be run every ~10 minutes by launchd (or manually).
#
# What it does, in order:
#   1. Probe the active run's health (process, log progress, hard wall).
#   2. If the run finished GREEN and its card is completed -> relay the
#      next pending task automatically (bounded per day).
#   3. If anything needs judgment -> write an alert for the Codex duty
#      session and post a macOS notification. Never improvises.
#
# Safety: relay only on green; freeze on blocked/violation/escalation;
# kill switch = delete .hermes/autopilot.enabled; max dispatches/day.

set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
H="$ROOT/.hermes"
LOG="$H/autopilot.log"
ALERTS="$H/alerts.log"
ENABLED="$H/autopilot.enabled"
MAX_DISPATCH_PER_DAY=6
# shellcheck disable=SC1091
[ -f "$H/config.env" ] && . "$H/config.env"
R_HOST="${HERMES_REMOTE_HOST:-100.92.143.96}"; R_PORT="${HERMES_REMOTE_PORT:-2222}"
R_USER="${HERMES_REMOTE_USER:-lenovo}"; R_WD="${HERMES_REMOTE_WORKDIR:-/home/lenovo/oskernel2025-x}"
SSH="ssh -o BatchMode=yes -o ConnectTimeout=6 -p $R_PORT $R_USER@$R_HOST"

ts() { date '+%F %T'; }
log() { echo "[$(ts)] $*" >> "$LOG"; }
alert() { # alert <level> <msg> — notify user + record for duty session
  echo "[$(ts)] [$1] $2" >> "$ALERTS"
  log "ALERT($1): $2"
  osascript -e "display notification \"$2\" with title \"Hermes Autopilot [$1]\"" 2>/dev/null || true
}

[ -f "$ENABLED" ] || { log "disabled (no $ENABLED); probe-only mode"; }
[ -f "$H/ESCALATION-FOR-CLAUDE.md" ] && { log "escalation pending; frozen"; exit 0; }

# ---- 1. Find the newest run and probe it -------------------------------
RUN_DIR="$(ls -td "$H"/runs/TASK-* 2>/dev/null | head -1)"
RUN_ID="$(basename "${RUN_DIR:-none}")"
STATE="unknown"
if [ -n "$RUN_DIR" ]; then
  probe="$($SSH "
    ex=\$(cat $R_WD/.hermes/runs/$RUN_ID/exitStatus 2>/dev/null)
    alive=\$(pgrep -f \"$RUN_ID\" >/dev/null && echo yes || echo no)
    lt=\$(find /tmp $R_WD/.hermes/runs/$RUN_ID -maxdepth 2 -name '*.log' -newer /tmp -mmin -25 2>/dev/null | head -1)
    cl=\$(stat -c %Y $R_WD/.hermes/runs/$RUN_ID/codex.log 2>/dev/null || echo 0)
    now=\$(date +%s)
    echo \"ex=\${ex:-running} alive=\$alive clage=\$((now-cl))\"
  " 2>/dev/null)" || probe="ssh-failed"
  log "probe $RUN_ID: $probe"
  case "$probe" in
    ssh-failed) alert WARN "SSH probe failed for $RUN_ID (network?)"; exit 0 ;;
    *"alive=yes"*)
      clage=$(sed -n 's/.*clage=\([0-9]*\).*/\1/p' <<<"$probe")
      if [ "${clage:-0}" -gt 1500 ]; then
        alert ACT "E1 suspected: $RUN_ID alive but codex.log quiet ${clage}s — duty session must deep-probe/rescue"
      fi
      exit 0 ;;  # run in progress; nothing else to do
    *"ex=running"*"alive=no"*)
      alert ACT "stale state: $RUN_ID has no process but no exitStatus — duty session should finalize (hermes-finalize-run.sh)"
      exit 0 ;;
  esac
fi

# ---- 2. Run is finished. Decide relay vs alert --------------------------
CARD_OF_RUN="$(sed -n 's/^\(TASK-[0-9]\{3\}\).*/\1/p' <<<"$RUN_ID" | head -1)"
status_of() { awk -v t="### $1" '$0 ~ t {f=1} f && /^Status:/ {print $2; exit}' "$ROOT/TASK_QUEUE.md"; }
CARD_STATUS="$(status_of "$CARD_OF_RUN")"
log "finished run=$RUN_ID card=$CARD_OF_RUN status=${CARD_STATUS:-?}"

case "${CARD_STATUS:-}" in
  completed)
    # green path: relay next pending
    [ -f "$ENABLED" ] || { alert INFO "$CARD_OF_RUN completed; relay disabled (enable: touch $ENABLED)"; exit 0; }
    today="$(date +%F)"; n="$(grep -c "DISPATCHED $today" "$LOG" 2>/dev/null || echo 0)"
    if [ "$n" -ge "$MAX_DISPATCH_PER_DAY" ]; then
      alert WARN "dispatch cap reached ($n/$MAX_DISPATCH_PER_DAY today); holding relay"; exit 0
    fi
    NEXT="$(awk '/^### TASK-/{id=$2; sub(/:.*/,"",id)} /^Status: pending/{print id; exit}' "$ROOT/TASK_QUEUE.md")"
    if [ -z "$NEXT" ]; then alert INFO "queue has no pending task — endgame?"; exit 0; fi
    log "DISPATCHED $today $NEXT (after $CARD_OF_RUN green)"
    alert INFO "relaying: $NEXT dispatched automatically"
    "$ROOT/scripts/hermes-run-task.sh" "$NEXT" >> "$LOG" 2>&1 || alert ACT "dispatch of $NEXT FAILED — duty session investigate"
    ;;
  blocked|failed)
    alert ACT "E4: $CARD_OF_RUN closed ${CARD_STATUS} — duty session must run boundary review + RUNBOOK E4"
    ;;
  *)
    alert ACT "run $RUN_ID finished but card status is '${CARD_STATUS:-unset}' — duty session must do boundary review (E7) and set status"
    ;;
esac
exit 0
