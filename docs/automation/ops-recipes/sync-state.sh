#!/bin/bash
# sync-state.sh — Snapshot service health, git branches, and file integrity
# into state/ JSON files for your agent to read on each activation.
#
# Usage: ./sync-state.sh
# Trigger: cron (every 1–5 min) or agent heartbeat

set -euo pipefail

# ─── Configuration ───────────────────────────────────────────────────────────
STATE_DIR="${OPENCLAW_STATE_DIR:-$HOME/.openclaw/workspace/state}"
NOW=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

# Services to monitor: name=port
declare -A SERVICES=(
  ["my-app"]=3000
  ["api"]=3001
  # Add your services here
)

# Repos to monitor: name="path:expected_branch"
declare -A REPOS=(
  ["my-app"]="$HOME/projects/my-app:main"
  # Add your repos here
)

# File to track for integrity (SHA-256). Leave empty to skip.
INTEGRITY_FILE="${OPENCLAW_INTEGRITY_FILE:-$HOME/.openclaw/workspace/SOUL.md}"

# ─── Service Health ──────────────────────────────────────────────────────────
mkdir -p "$STATE_DIR"

up_or_down() { [[ "$1" == "200" || "$1" == "304" ]] && echo "UP" || echo "DOWN"; }

SVC_JSON="{"
SVC_JSON+="\"lastChecked\":\"$NOW\",\"services\":{"
FIRST=true
for name in "${!SERVICES[@]}"; do
  port="${SERVICES[$name]}"
  code=$(curl -s -o /dev/null -w "%{http_code}" --connect-timeout 2 "http://localhost:$port/" 2>/dev/null || echo "000")
  $FIRST || SVC_JSON+=","
  FIRST=false
  SVC_JSON+="\"$name\":{\"port\":$port,\"status\":\"$(up_or_down "$code")\",\"httpCode\":$code}"
done
SVC_JSON+="}}"
echo "$SVC_JSON" > "$STATE_DIR/servers.json"

# ─── Branch Check ────────────────────────────────────────────────────────────
BR_JSON="{\"lastChecked\":\"$NOW\",\"branches\":{"
FIRST=true
for name in "${!REPOS[@]}"; do
  IFS=':' read -r repo_path expected <<< "${REPOS[$name]}"
  actual=$(git -C "$repo_path" branch --show-current 2>/dev/null || echo "unknown")
  dirty=$(git -C "$repo_path" status --porcelain 2>/dev/null | wc -l | tr -d ' ')
  match=$([[ "$actual" == "$expected" ]] && echo true || echo false)
  $FIRST || BR_JSON+=","
  FIRST=false
  BR_JSON+="\"$name\":{\"actual\":\"$actual\",\"expected\":\"$expected\",\"match\":$match,\"dirty\":$dirty}"
done
BR_JSON+="}}"
echo "$BR_JSON" > "$STATE_DIR/branch-check.json"

# ─── Integrity Check ────────────────────────────────────────────────────────
if [[ -n "$INTEGRITY_FILE" && -f "$INTEGRITY_FILE" ]]; then
  CURRENT_HASH=$(shasum -a 256 "$INTEGRITY_FILE" 2>/dev/null | cut -d' ' -f1)
  KNOWN_HASH_FILE="$STATE_DIR/integrity-hash.txt"

  if [[ -f "$KNOWN_HASH_FILE" ]]; then
    KNOWN_HASH=$(cat "$KNOWN_HASH_FILE")
  else
    echo "$CURRENT_HASH" > "$KNOWN_HASH_FILE"
    KNOWN_HASH="$CURRENT_HASH"
  fi

  if [[ "$CURRENT_HASH" != "$KNOWN_HASH" ]]; then
    echo "{\"alert\":\"Integrity file changed\",\"file\":\"$INTEGRITY_FILE\",\"current\":\"$CURRENT_HASH\",\"expected\":\"$KNOWN_HASH\",\"time\":\"$NOW\"}" \
      > "$STATE_DIR/security-alert.json"
  else
    rm -f "$STATE_DIR/security-alert.json"
  fi
fi

echo "State sync complete: $NOW"
