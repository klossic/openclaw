#!/bin/bash
# outage-monitor.sh — Check production endpoints and write structured alerts
#
# Usage: ./outage-monitor.sh
# Trigger: cron (every 5–15 min)

set -euo pipefail

# ─── Configuration ───────────────────────────────────────────────────────────
STATE_DIR="${OPENCLAW_STATE_DIR:-$HOME/.openclaw/workspace/state}"
ALERTS_FILE="$STATE_DIR/outage-alerts.json"
TIMEOUT_SECONDS=10

# Production endpoints to monitor (comment out with # to skip)
ENDPOINTS=(
  "https://example.com"
  "https://api.example.com/health"
  # "https://staging.example.com"
)

# ─── Checks ──────────────────────────────────────────────────────────────────
mkdir -p "$STATE_DIR"
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')

HEALTHY=()
FAILED=()

echo "🔍 Starting outage monitoring at $TIMESTAMP"

for endpoint in "${ENDPOINTS[@]}"; do
  [[ "$endpoint" =~ ^# ]] && continue

  HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" --max-time "$TIMEOUT_SECONDS" "$endpoint" 2>/dev/null) || true
  CURL_EXIT=$?

  if [[ $CURL_EXIT -eq 0 && "$HTTP_CODE" == "200" ]]; then
    echo "✅ $endpoint (HTTP $HTTP_CODE)"
    HEALTHY+=("$endpoint")
  else
    if [[ $CURL_EXIT -eq 28 ]]; then
      echo "❌ $endpoint (timeout)"
      FAILED+=("$endpoint:timeout")
    elif [[ $CURL_EXIT -ne 0 ]]; then
      echo "❌ $endpoint (curl error $CURL_EXIT)"
      FAILED+=("$endpoint:curl_error_$CURL_EXIT")
    else
      echo "❌ $endpoint (HTTP $HTTP_CODE)"
      FAILED+=("$endpoint:http_$HTTP_CODE")
    fi
  fi
done

# ─── Report ──────────────────────────────────────────────────────────────────
TOTAL=$(( ${#HEALTHY[@]} + ${#FAILED[@]} ))

if [[ ${#FAILED[@]} -gt 0 ]]; then
  STATUS="ALERT"
  echo "🚨 OUTAGE: ${#FAILED[@]} of $TOTAL endpoints failing"
else
  STATUS="HEALTHY"
  echo "✅ All $TOTAL endpoints healthy"
fi

# Build JSON
{
  echo "{"
  echo "  \"timestamp\": \"$TIMESTAMP\","
  echo "  \"status\": \"$STATUS\","
  echo "  \"failed_endpoints\": ["
  for i in "${!FAILED[@]}"; do
    comma=","; [[ $i -eq $(( ${#FAILED[@]} - 1 )) ]] && comma=""
    echo "    \"${FAILED[$i]}\"$comma"
  done
  echo "  ],"
  echo "  \"healthy_endpoints\": ["
  for i in "${!HEALTHY[@]}"; do
    comma=","; [[ $i -eq $(( ${#HEALTHY[@]} - 1 )) ]] && comma=""
    echo "    \"${HEALTHY[$i]}\"$comma"
  done
  echo "  ],"
  echo "  \"summary\": \"${#FAILED[@]} of $TOTAL failing\""
  echo "}"
} > "$ALERTS_FILE"

echo "📝 Written to $ALERTS_FILE"
