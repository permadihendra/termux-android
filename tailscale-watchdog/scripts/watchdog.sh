#!/bin/sh
# watchdog.sh — main monitoring and decision loop

BASE="$(cd "$(dirname "$0")/.." && pwd)"
. "$BASE/config/watchdog.conf"
. "$BASE/scripts/logger.sh"
. "$BASE/scripts/health-check.sh"

LOCK="$BASE/logs/watchdog.lock"
if [ -f "$LOCK" ] && kill -0 "$(cat "$LOCK")" 2>/dev/null; then
    echo "watchdog already running" >&2
    exit 1
fi
echo $$ > "$LOCK"
trap 'rm -f "$LOCK"; exit' INT TERM EXIT

attempts=0
last_recovery=0

while true; do
    run_health_check
    rc=$?
    if [ "$rc" -eq 0 ]; then
        attempts=0
        sleep "${CHECK_INTERVAL:-900}"
        continue
    fi
    # Temporary failure: retry
    sleep "${RETRY_DELAY:-30}"
    run_health_check
    rc=$?
    [ "$rc" -eq 0 ] && { attempts=0; sleep "${CHECK_INTERVAL:-900}"; continue; }

    # Confirmed failure
    now=$(date +%s)
    if [ $((now - last_recovery)) -lt "${RECOVERY_COOLDOWN:-1800}" ]; then
        log WARN RECOVERY_COOLDOWN_ACTIVE
        sleep "${CHECK_INTERVAL:-900}"
        continue
    fi
    if [ "$attempts" -ge "${MAX_RECOVERY_ATTEMPTS:-2}" ]; then
        log WARN MAX_RECOVERY_ATTEMPTS_REACHED
        sleep "${CHECK_INTERVAL:-900}"
        continue
    fi
    . "$BASE/scripts/recovery.sh"
    run_recovery
    rc=$?
    attempts=$((attempts + 1))
    last_recovery=$(date +%s)
    if [ "$rc" -eq 0 ]; then
        attempts=0
    fi
    sleep "${CHECK_INTERVAL:-900}"
done
" path="/Users/920084/android-projects/termux-android/tailscale-watchdog/scripts/watchdog.sh