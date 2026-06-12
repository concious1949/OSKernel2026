#!/usr/bin/env bash
# Wrapper that launchd invokes to run one Codex duty cycle.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
cd "$ROOT"
# Skip entirely if an escalation is pending (Claude/user must clear it).
[ -f .hermes/ESCALATION-FOR-CLAUDE.md ] && exit 0
# Skip if no new alert lines since the last DUTY-ACK and a run is healthy:
# cheap pre-filter so most cycles cost zero tokens.
if [ -f .hermes/alerts.log ]; then
  last_ack=$(grep -n "DUTY-ACK" .hermes/alerts.log | tail -1 | cut -d: -f1)
  total=$(wc -l < .hermes/alerts.log)
  new=$(( total - ${last_ack:-0} ))
else
  new=0
fi
if [ "$new" -eq 0 ]; then
  echo "[$(date '+%F %T')] duty pre-filter: no new alerts, skip codex" >> .hermes/duty.log
  exit 0
fi
echo "[$(date '+%F %T')] duty: $new new alert line(s), invoking codex" >> .hermes/duty.log
codex exec --cd "$ROOT" "$(cat .hermes/CODEX-DUTY-PROMPT.md)" >> .hermes/duty.log 2>&1
