#!/bin/bash
# cron-watchdog.sh — Detect silent cron failures, downed servers, and security alerts
#
# Usage: ./cron-watchdog.sh
# Trigger: agent heartbeat or cron (every 5 min)
# Exit 1 if any alerts found, 0 if all clear.

set -euo pipefail

# ─── Configuration ───────────────────────────────────────────────────────────
STATE_DIR="${OPENCLAW_STATE_DIR:-$HOME/.openclaw/workspace/state}"
PORTS="${OPENCLAW_WATCH_PORTS:-3000 3001}"  # space-separated list of ports

# ─── Checks ──────────────────────────────────────────────────────────────────
ALERTS=""

echo "Cron watchdog running at $(date)"

# 1. Check crons.json for consecutive errors
if [[ -f "$STATE_DIR/crons.json" ]]; then
  ERRORS=$(python3 -c "
import json, sys
with open('$STATE_DIR/crons.json') as f:
    data = json.load(f)
for name, job in data.get('jobs', {}).items():
    if job.get('consecutiveErrors', 0) > 0:
        print(f'CRON ALERT: {name} has {job[\"consecutiveErrors\"]} consecutive errors')
" 2>/dev/null) || true
  [[ -n "${ERRORS:-}" ]] && ALERTS+="$ERRORS"$'\n'
fi

# 2. Check for security alerts from sync-state
if [[ -f "$STATE_DIR/security-alert.json" ]]; then
  ALERTS+="SECURITY ALERT: $(cat "$STATE_DIR/security-alert.json")"$'\n'
fi

# 3. Check local servers
for port in $PORTS; do
  code=$(curl -s -o /dev/null -w "%{http_code}" --connect-timeout 2 "http://localhost:$port/" 2>/dev/null || echo "000")
  if [[ "$code" != "200" && "$code" != "304" ]]; then
    ALERTS+="SERVER DOWN: port $port returned $code"$'\n'
  fi
done

# ─── Report ──────────────────────────────────────────────────────────────────
if [[ -n "$ALERTS" ]]; then
  echo "=== ALERTS FOUND ==="
  echo "$ALERTS"
  echo "$ALERTS" > "$STATE_DIR/watchdog-alerts.txt"
  exit 1
else
  echo "All clear. No alerts."
  rm -f "$STATE_DIR/watchdog-alerts.txt"
  exit 0
fi
