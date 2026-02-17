---
title: Ops Monitoring Recipes
description: Community-contributed shell scripts for monitoring OpenClaw agents, services, and cron jobs.
---

# Ops Monitoring Recipes

These battle-tested shell scripts help you keep your OpenClaw setup healthy. Drop them into your workspace, wire them to cron or your agent's heartbeat, and get early warning when things go sideways.

| Script | Purpose | Trigger |
|--------|---------|---------|
| [`sync-state.sh`](#sync-statesh) | Snapshot service health, git branches, and file-integrity into `state/` JSON files | Heartbeat / cron |
| [`outage-monitor.sh`](#outage-monitorsh) | Check production endpoints and write structured alerts | Cron (every 5–15 min) |
| [`cron-watchdog.sh`](#cron-watchdogsh) | Detect silent cron failures, server outages, and security alerts | Heartbeat |

---

## sync-state.sh

Polls local dev servers and git repos, then writes structured JSON to `state/`. Your agent can read these files on every activation to know the current situation without running expensive checks inline.

**What it checks:**
- HTTP status of configurable `localhost` ports
- Current git branch vs expected branch per repo
- Uncommitted file count (dirty working tree)
- SHA-256 integrity of a critical file (e.g. `SOUL.md`)

<<< @/automation/ops-recipes/sync-state.sh

### Configuration

Edit the variables at the top of the script:

| Variable | Description |
|----------|-------------|
| `STATE_DIR` | Where JSON output lands (default: `~/.openclaw/workspace/state`) |
| `SERVICES` | Associative array of `name → port` pairs |
| `REPOS` | Associative array of `name → path:expected_branch` |
| `INTEGRITY_FILE` | Path to a file whose SHA-256 hash is tracked |

---

## outage-monitor.sh

Curls a list of production URLs and writes a JSON report. Distinguishes between timeouts, connection errors, and bad HTTP codes.

<<< @/automation/ops-recipes/outage-monitor.sh

### Configuration

Edit the `ENDPOINTS` array to list your production URLs. Commented lines (starting with `#`) are skipped automatically.

---

## cron-watchdog.sh

A meta-monitor: it checks whether your *other* monitoring is still running. Reads `state/crons.json` for consecutive-error counts, scans for security alerts, and verifies local servers are responsive.

<<< @/automation/ops-recipes/cron-watchdog.sh

### Configuration

| Variable | Description |
|----------|-------------|
| `STATE_DIR` | Path to your state directory |
| `PORTS` | Space-separated list of ports to verify |

---

## Wiring It Up

### Option A: Cron

```bash
# Every 5 minutes — sync state + watchdog
*/5 * * * * ~/.openclaw/workspace/scripts/sync-state.sh >> /tmp/sync-state.log 2>&1
*/5 * * * * ~/.openclaw/workspace/scripts/cron-watchdog.sh >> /tmp/watchdog.log 2>&1

# Every 15 minutes — production outage check
*/15 * * * * ~/.openclaw/workspace/scripts/outage-monitor.sh >> /tmp/outage.log 2>&1
```

### Option B: Agent Heartbeat

Have your agent call the scripts on each activation:

```markdown
## Every Activation
1. Run `sync-state.sh`
2. Read `state/servers.json` — are services up?
3. Read `state/watchdog-alerts.txt` — any silent failures?
4. Proceed with task
```

### Option C: OpenClaw Cron

Add entries to your OpenClaw cron config so the gateway runs them on schedule, with results available to your agent via state files.

---

## Contributing

Have a monitoring recipe that works well with OpenClaw? Open a PR adding it to this directory. Keep scripts POSIX-compatible where possible (bash 4+ is fine for associative arrays).
