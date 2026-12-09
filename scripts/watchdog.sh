#!/bin/sh
# watchdog.sh — main monitoring and decision loop

BASE="$(cd "$(dirname "$0")/.." && pwd)"
CONF="$BASE/config/watchdog.conf"
[ -f "$CONF" ] || CONF="$BASE/config/watchdog.conf.example"
. "$CONF"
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

    # Temporary failure: quick retry before declaring a confirmed failure.
    sleep "${RETRY_DELAY:-30}"
    run_health_check
    rc=$?
    if [ "$rc" -eq 0 ]; then
        attempts=0
        next_sleep
        continue
    fi

    # A dead peer is not the phone's Tailscale failing. Do not restart the VPN
    # for it; keep checking until the peer comes back.
    if [ "$rc" -eq 3 ]; then
        log WARN PEER_UNREACHABLE_NO_RECOVERY
        sleep "${FAILURE_RETRY_INTERVAL:-600}"
        continue
    fi

    # Confirmed failure: decide whether recovery is allowed.
    now=$(date +%s)
    if [ $((now - last_recovery)) -lt "${RECOVERY_COOLDOWN:-1800}" ]; then
        log WARN RECOVERY_COOLDOWN_ACTIVE
    elif [ "$attempts" -ge "${MAX_RECOVERY_ATTEMPTS:-2}" ]; then
        log WARN MAX_RECOVERY_ATTEMPTS_REACHED
    else
        . "$BASE/scripts/recovery.sh"
        run_recovery
        rc=$?
        attempts=$((attempts + 1))
        last_recovery=$(date +%s)
        [ "$rc" -eq 0 ] && attempts=0
    fi

    # Still unhealthy: keep rechecking frequently until healthy,
    # then the next healthy pass resumes the normal schedule.
    sleep "${FAILURE_RETRY_INTERVAL:-600}"
done