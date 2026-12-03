#!/bin/sh
# watchdog.sh — main monitoring and decision loop

BASE="$(cd "$(dirname "$0")/.." && pwd)"
. "$BASE/config/watchdog.conf"
. "$BASE/scripts/logger.sh"
. "$BASE/scripts/health-check.sh"

LOCK="$BASE/logs/watchdog.lock"
if command -v flock >/dev/null 2>&1; then
    exec 9>"$LOCK"
    if ! flock -n 9; then
        echo "watchdog already running" >&2
        exit 1
    fi
else
    if [ -f "$LOCK" ] && kill -0 "$(cat "$LOCK")" 2>/dev/null; then
        echo "watchdog already running" >&2
        exit 1
    fi
fi
echo $$ > "$LOCK"
trap 'rm -f "$LOCK"; exit' INT TERM EXIT

attempts=0
last_recovery=0

next_sleep() {
    now=$(date +%s)
    best=""
    for t in ${SCHEDULE_TIMES:-"06:00 11:00 16:00"}; do
        hh=${t%%:*}
        mm=${t##*:}
        # today's epoch for that time
        cand=$(date -d "today $hh:$mm" +%s 2>/dev/null)
        [ -z "$cand" ] && continue
        if [ "$cand" -le "$now" ]; then
            cand=$((cand + 86400))
        fi
        if [ -z "$best" ] || [ "$cand" -lt "$best" ]; then
            best=$cand
        fi
    done
    [ -z "$best" ] && best=$((now + 3600))
    sleep $((best - now))
}

while true; do
    run_health_check
    rc=$?
    if [ "$rc" -eq 0 ]; then
        attempts=0
        next_sleep
        continue
    fi
    # Temporary failure: retry
    sleep "${RETRY_DELAY:-30}"
    run_health_check
    rc=$?
    [ "$rc" -eq 0 ] && { attempts=0; next_sleep; continue; }

    # Confirmed failure
    now=$(date +%s)
    if [ $((now - last_recovery)) -lt "${RECOVERY_COOLDOWN:-1800}" ]; then
        log WARN RECOVERY_COOLDOWN_ACTIVE
        next_sleep
        continue
    fi
    if [ "$attempts" -ge "${MAX_RECOVERY_ATTEMPTS:-2}" ]; then
        log WARN MAX_RECOVERY_ATTEMPTS_REACHED
        next_sleep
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
    next_sleep
done